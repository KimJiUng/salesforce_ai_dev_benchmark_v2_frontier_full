public with sharing class OpportunityPipelineHandler {

    public static void enqueueRollup() {
        Set<Id> accountIds = new Set<Id>();

        if (Trigger.isInsert || Trigger.isUndelete) {
            for (Opportunity o : (List<Opportunity>) Trigger.new) {
                if (o.AccountId != null) accountIds.add(o.AccountId);
            }
        } else if (Trigger.isDelete) {
            for (Opportunity o : (List<Opportunity>) Trigger.old) {
                if (o.AccountId != null) accountIds.add(o.AccountId);
            }
        } else if (Trigger.isUpdate) {
            Map<Id, Opportunity> oldMap = (Map<Id, Opportunity>) Trigger.oldMap;
            for (Opportunity o : (List<Opportunity>) Trigger.new) {
                Opportunity p = oldMap.get(o.Id);
                if (o.Amount != p.Amount || o.IsClosed != p.IsClosed
                        || o.AccountId != p.AccountId) {
                    if (o.AccountId != null) accountIds.add(o.AccountId);
                    if (p.AccountId != null) accountIds.add(p.AccountId);
                }
            }
        }
        if (accountIds.isEmpty()) return;

        List<Rollup_Recalculation_Request__c> rows =
                new List<Rollup_Recalculation_Request__c>();
        for (Id accId : accountIds) {
            rows.add(new Rollup_Recalculation_Request__c(
                Account__c = accId,
                Status__c  = 'Pending'
            ));
        }
        Database.upsert(rows, Rollup_Recalculation_Request__c.Account__c, false);
    }
}
