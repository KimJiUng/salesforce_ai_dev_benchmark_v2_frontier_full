trigger OpportunityErpTrigger_Bad on Opportunity (after update) {
    for (Opportunity o : Trigger.new) {
        Opportunity oldOpp = Trigger.oldMap.get(o.Id);
        if (o.StageName == 'Closed Won' && oldOpp.StageName != 'Closed Won') {
            System.enqueueJob(new OpportunityErpSync_Bad(o.Id));
        }
    }
}

public class OpportunityErpSync_Bad implements Queueable, Database.AllowsCallouts {
    private Id oppId;
    public OpportunityErpSync_Bad(Id oppId) { this.oppId = oppId; }

    public void execute(QueueableContext qc) {
        Opportunity o = [SELECT Id, Name, Amount, CloseDate, Account.Name FROM Opportunity WHERE Id = :oppId];
        HttpRequest req = new HttpRequest();
        req.setEndpoint('callout:ERP/orders');
        req.setMethod('POST');
        req.setBody('{"opportunityId":"' + o.Id + '","amount":' + o.Amount + '}');
        HttpResponse res = new Http().send(req);
        if (res.getStatusCode() >= 300) {
            throw new CalloutException(res.getBody());
        }
        o.ERP_Sync_Status__c = 'Sent';
        update o;
    }
}
