trigger OpportunityTriggerBad on Opportunity (after insert, after update, after delete, after undelete) {
    Set<Id> accountIds = new Set<Id>();

    if (Trigger.isInsert || Trigger.isUpdate || Trigger.isUndelete) {
        for (Opportunity o : Trigger.new) {
            if (o.AccountId != null) accountIds.add(o.AccountId);
        }
    }
    if (Trigger.isUpdate || Trigger.isDelete) {
        for (Opportunity o : Trigger.old) {
            if (o.AccountId != null) accountIds.add(o.AccountId);
        }
    }

    for (Id accountId : accountIds) {
        Decimal total = 0;
        for (Opportunity o : [
            SELECT Id, Amount
            FROM Opportunity
            WHERE AccountId = :accountId AND IsClosed = false
        ]) {
            total += (o.Amount == null ? 0 : o.Amount);
        }
        Account a = [SELECT Id, Open_Pipeline__c FROM Account WHERE Id = :accountId];
        a.Open_Pipeline__c = total;
        update a;
    }
}
