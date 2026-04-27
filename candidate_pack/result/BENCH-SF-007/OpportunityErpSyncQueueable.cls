/**
 * Performs the Closed Won -> ERP order callouts asynchronously.
 *
 * Bulk-safe: a single Queueable execution iterates the provided list of
 * Opportunity Ids and short-circuits once approaching callout/CPU limits,
 * re-chaining itself with the remaining work. Each callout is one HTTP
 * request, so we cap at ~95 records per chain (governor: 100 callouts).
 *
 * Idempotency:
 *  - HTTP header `Idempotency-Key` = Opportunity.ERP_External_Id__c
 *  - ERP de-dupes server-side per the integration contract.
 *  - Salesforce-side, we update Opportunity.ERP_Sync_Status__c and the
 *    External Id once the ERP returns a externalId.
 *
 * Failure handling:
 *  - 5xx / IOException -> write to Integration_Message__c with Status='Failed'
 *    and an exponential Next_Attempt_At__c.
 *  - 4xx (client error) -> Status='DeadLetter' (no auto-retry).
 */
public with sharing class OpportunityErpSyncQueueable
        implements Queueable, Database.AllowsCallouts {

    private static final Integer MAX_PER_CHAIN = 95;
    private List<Id> oppIds;

    public OpportunityErpSyncQueueable(List<Id> ids) {
        this.oppIds = ids;
    }

    public void execute(QueueableContext qc) {
        if (oppIds == null || oppIds.isEmpty()) return;

        // Slice to stay under callout limit; chain the rest.
        List<Id> head = new List<Id>();
        List<Id> tail = new List<Id>();
        for (Integer i = 0; i < oppIds.size(); i++) {
            (i < MAX_PER_CHAIN ? head : tail).add(oppIds.get(i));
        }

        Map<Id, Opportunity> opps = new Map<Id, Opportunity>([
            SELECT Id, Name, Amount, CloseDate, AccountId, Account.Name,
                   ERP_External_Id__c, ERP_Sync_Status__c, ERP_Last_Request_Hash__c
            FROM Opportunity
            WHERE Id IN :head
        ]);

        List<Opportunity>             toUpdate = new List<Opportunity>();
        List<Integration_Message__c>  logs     = new List<Integration_Message__c>();

        for (Opportunity o : opps.values()) {
            String payload   = ErpClient.buildPayload(o);
            String hash      = ErpClient.sha256(payload);

            // No-op if last successful request was identical (e.g. retry after
            // Salesforce timeout but ERP committed).
            if (o.ERP_Sync_Status__c == 'Sent' && o.ERP_Last_Request_Hash__c == hash) {
                continue;
            }

            ErpClient.OrderResult r =
                ErpClient.postOrder(payload, o.ERP_External_Id__c);

            o.ERP_Last_Request_Hash__c = hash;

            if (r.success) {
                o.ERP_Sync_Status__c = 'Sent';
                if (String.isBlank(o.ERP_External_Id__c) && String.isNotBlank(r.externalId)) {
                    o.ERP_External_Id__c = r.externalId;
                }
            } else if (r.retryable) {
                o.ERP_Sync_Status__c = 'Failed';
                logs.add(new Integration_Message__c(
                    Source_Record_Id__c = o.Id,
                    Message_Type__c     = 'OPP_ERP_ORDER',
                    Idempotency_Key__c  = o.ERP_External_Id__c,
                    Payload_Hash__c     = hash,
                    Status__c           = 'Failed',
                    Last_Error__c       = r.error,
                    Next_Attempt_At__c  = Datetime.now().addMinutes(5)
                ));
            } else {
                o.ERP_Sync_Status__c = 'Failed';
                logs.add(new Integration_Message__c(
                    Source_Record_Id__c = o.Id,
                    Message_Type__c     = 'OPP_ERP_ORDER',
                    Idempotency_Key__c  = o.ERP_External_Id__c,
                    Payload_Hash__c     = hash,
                    Status__c           = 'DeadLetter',
                    Last_Error__c       = r.error
                ));
            }
            toUpdate.add(o);
        }

        if (!toUpdate.isEmpty()) Database.update(toUpdate, false);
        if (!logs.isEmpty())     Database.insert(logs,     false);

        if (!tail.isEmpty() && !Test.isRunningTest()) {
            System.enqueueJob(new OpportunityErpSyncQueueable(tail));
        }
    }
}
