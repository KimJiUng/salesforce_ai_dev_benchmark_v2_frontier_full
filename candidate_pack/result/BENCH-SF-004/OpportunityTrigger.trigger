trigger OpportunityTrigger on Opportunity (after insert, after update, after delete, after undelete) {
    Set<Id> accountIds = new Set<Id>();
    
    if (Trigger.isInsert || Trigger.isUndelete) {
        for (Opportunity o : Trigger.new) {
            if (o.AccountId != null) {
                accountIds.add(o.AccountId);
            }
        }
    }
    
    if (Trigger.isUpdate) {
        for (Opportunity o : Trigger.new) {
            Opportunity oldO = Trigger.oldMap.get(o.Id);
            if (o.AccountId != oldO.AccountId || o.Amount != oldO.Amount || o.IsClosed != oldO.IsClosed) {
                if (o.AccountId != null) accountIds.add(o.AccountId);
                if (oldO.AccountId != null) accountIds.add(oldO.AccountId);
            }
        }
    }
    
    if (Trigger.isDelete) {
        for (Opportunity o : Trigger.old) {
            if (o.AccountId != null) {
                accountIds.add(o.AccountId);
            }
        }
    }
    
    if (!accountIds.isEmpty()) {
        OpportunityPipelineService.updateAccountOpenPipeline(accountIds);
    }
}
