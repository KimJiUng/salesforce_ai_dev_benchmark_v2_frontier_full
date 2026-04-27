/**
 * Selects Opportunities that just transitioned to Closed Won and enqueues a
 * single Queueable carrying ALL of them — no callouts in trigger context, and
 * we never spin up one job per record.
 *
 * Idempotency seed:
 *  - We populate Opportunity.ERP_External_Id__c (External Id, Unique) with a
 *    deterministic value derived from Opportunity.Id BEFORE enqueueing. Because
 *    the field is Unique-External-Id, a re-fire of the trigger cannot create a
 *    duplicate seed, and the Queueable can use this value as the
 *    `Idempotency-Key` HTTP header so ERP de-duplicates server-side.
 */
public with sharing class OpportunityErpDispatcher {

    @TestVisible private static final String CLOSED_WON = 'Closed Won';

    public static void dispatch(List<Opportunity> newList, Map<Id, Opportunity> oldMap) {
        if (newList == null || newList.isEmpty()) return;

        Set<Id> winning = new Set<Id>();
        for (Opportunity o : newList) {
            Boolean isNowWon = o.StageName == CLOSED_WON;
            if (!isNowWon) continue;
            if (oldMap == null) {
                winning.add(o.Id);                    // insert
            } else {
                Opportunity prev = oldMap.get(o.Id);
                if (prev != null && prev.StageName != CLOSED_WON) {
                    winning.add(o.Id);                 // transitioned now
                }
            }
        }
        if (winning.isEmpty()) return;

        // Stamp idempotency seed up-front so retries reuse the same key.
        // Read fresh from DB to avoid blowing up the trigger if other handlers
        // already mutated `newList`.
        List<Opportunity> toStamp = new List<Opportunity>();
        for (Opportunity o : [
            SELECT Id, ERP_External_Id__c, ERP_Sync_Status__c
            FROM Opportunity
            WHERE Id IN :winning
        ]) {
            if (String.isBlank(o.ERP_External_Id__c)) {
                o.ERP_External_Id__c = 'OPP-' + o.Id;
            }
            if (o.ERP_Sync_Status__c != 'Sent' && o.ERP_Sync_Status__c != 'In Progress') {
                o.ERP_Sync_Status__c = 'Pending';
            }
            toStamp.add(o);
        }
        if (!toStamp.isEmpty()) {
            // We are in `after insert/update` so we cannot update Trigger.new.
            // We can update the records via DML; this fires the same trigger,
            // so the dispatcher must be idempotent on stage transition (which
            // it is — only Closed Won transitions enqueue).
            update toStamp;
        }

        // Enqueue a single job carrying all winning Ids. Test context: enqueueJob
        // is allowed but only one queueable is actually run per Test.startTest/stopTest.
        if (!System.isFuture() && !System.isQueueable() && !System.isBatch()) {
            System.enqueueJob(new OpportunityErpSyncQueueable(new List<Id>(winning)));
        }
    }
}
