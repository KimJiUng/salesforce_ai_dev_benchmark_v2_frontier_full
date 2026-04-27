public with sharing class OpenPipelineRollupCalculator {

    public static void recalc(Set<Id> accountIds) {
        if (accountIds == null || accountIds.isEmpty()) return;

        Map<Id, Decimal> totals = new Map<Id, Decimal>();
        for (Id a : accountIds) totals.put(a, 0);

        for (AggregateResult ar : [
            SELECT AccountId, SUM(Amount) total
            FROM   Opportunity
            WHERE  AccountId IN :accountIds
              AND  IsClosed = false
            GROUP BY AccountId
        ]) {
            Decimal sum = (Decimal) ar.get('total');
            totals.put((Id) ar.get('AccountId'), sum == null ? 0 : sum);
        }

        Map<Id, Account> current = new Map<Id, Account>(
            [SELECT Id, Open_Pipeline__c FROM Account WHERE Id IN :accountIds]
        );
        List<Account> upd = new List<Account>();
        for (Id accId : accountIds) {
            Account a = current.get(accId);
            if (a == null) continue;
            Decimal newVal = totals.get(accId);
            if (a.Open_Pipeline__c == null || a.Open_Pipeline__c != newVal) {
                upd.add(new Account(Id = accId, Open_Pipeline__c = newVal));
            }
        }
        if (!upd.isEmpty()) Database.update(upd, false);
    }
}
