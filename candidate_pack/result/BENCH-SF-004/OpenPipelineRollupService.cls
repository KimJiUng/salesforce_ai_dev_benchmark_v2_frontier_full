/**
 * Computes Account.Open_Pipeline__c via a single AggregateResult and a single DML.
 *
 * Total cost regardless of trigger size: 2 SOQL + 1 DML.
 * Skips Account update when calculated value equals current value to avoid
 * UNABLE_TO_LOCK_ROW thrash and unnecessary trigger cascades.
 */
public with sharing class OpenPipelineRollupService {

    public static void recalc(Set<Id> accountIds) {
        if (accountIds == null || accountIds.isEmpty()) return;

        // 1) Aggregate open pipeline once for all touched Accounts.
        Map<Id, Decimal> totals = new Map<Id, Decimal>();
        for (Id accId : accountIds) totals.put(accId, 0); // ensure zero for "now empty" accounts

        for (AggregateResult ar : [
            SELECT AccountId, SUM(Amount) total
            FROM Opportunity
            WHERE AccountId IN :accountIds
              AND IsClosed = false
            GROUP BY AccountId
        ]) {
            Id    accId = (Id)      ar.get('AccountId');
            Decimal sum = (Decimal) ar.get('total');
            totals.put(accId, sum == null ? 0 : sum);
        }

        // 2) Read current values to skip no-op writes (avoids row-lock thrash).
        Map<Id, Account> current = new Map<Id, Account>(
            [SELECT Id, Open_Pipeline__c FROM Account WHERE Id IN :accountIds]
        );

        List<Account> toUpdate = new List<Account>();
        for (Id accId : accountIds) {
            Account existing = current.get(accId);
            if (existing == null) continue; // Account hard-deleted in same transaction
            Decimal newVal = totals.get(accId);
            Decimal cur    = existing.Open_Pipeline__c;
            if (cur == null || cur != newVal) {
                toUpdate.add(new Account(Id = accId, Open_Pipeline__c = newVal));
            }
        }

        if (!toUpdate.isEmpty()) {
            // allOrNone=false: per-Account failures (e.g. validation) don't block the trigger.
            Database.update(toUpdate, false);
        }
    }
}
