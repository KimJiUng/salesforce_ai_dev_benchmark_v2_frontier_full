# BENCH-SF-004 - Governor Limit Refactor

## 1. Existing code problems

- Runs one Opportunity query per Account.
- Runs one Account query per Account.
- Runs one Account update per Account.
- Performs SOQL and DML inside loops, causing query/DML governor failures.
- Recalculates old and new Accounts but does not handle AccountId changes efficiently.
- Does not use aggregate SOQL even though the result is a grouped sum.

## 2. Refactored trigger

```apex
trigger OpportunityPipelineTrigger on Opportunity (
    after insert,
    after update,
    after delete,
    after undelete
) {
    OpportunityPipelineRollupHandler.rollup(Trigger.new, Trigger.old, Trigger.isDelete);
}
```

## 3. Handler/service class

```apex
public with sharing class OpportunityPipelineRollupHandler {
    public static void rollup(List<Opportunity> newRows, List<Opportunity> oldRows, Boolean isDelete) {
        Set<Id> accountIds = collectAccountIds(newRows, oldRows);
        if (accountIds.isEmpty()) {
            return;
        }

        Map<Id, Decimal> totalsByAccountId = new Map<Id, Decimal>();
        for (AggregateResult ar : [
            SELECT AccountId accountId, SUM(Amount) total
            FROM Opportunity
            WHERE AccountId IN :accountIds
            AND IsClosed = false
            GROUP BY AccountId
        ]) {
            totalsByAccountId.put((Id) ar.get('accountId'), (Decimal) ar.get('total'));
        }

        List<Account> updates = new List<Account>();
        for (Account a : [
            SELECT Id, Open_Pipeline__c
            FROM Account
            WHERE Id IN :accountIds
        ]) {
            Decimal newTotal = totalsByAccountId.containsKey(a.Id) ? totalsByAccountId.get(a.Id) : 0;
            if (a.Open_Pipeline__c != newTotal) {
                updates.add(new Account(Id = a.Id, Open_Pipeline__c = newTotal));
            }
        }

        if (!updates.isEmpty()) {
            update updates;
        }
    }

    private static Set<Id> collectAccountIds(List<Opportunity> newRows, List<Opportunity> oldRows) {
        Set<Id> accountIds = new Set<Id>();
        if (newRows != null) {
            for (Opportunity opp : newRows) {
                if (opp.AccountId != null) {
                    accountIds.add(opp.AccountId);
                }
            }
        }
        if (oldRows != null) {
            for (Opportunity opp : oldRows) {
                if (opp.AccountId != null) {
                    accountIds.add(opp.AccountId);
                }
            }
        }
        return accountIds;
    }
}
```

## 4. Test class

```apex
@IsTest
private class OpportunityPipelineRollupHandlerTest {
    @IsTest
    static void insertUpdateDeleteUndeleteAndAccountMove() {
        Account a1 = new Account(Name = 'Rollup A');
        Account a2 = new Account(Name = 'Rollup B');
        insert new List<Account>{ a1, a2 };

        Opportunity opp = new Opportunity(
            Name = 'Open Opp',
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(15),
            Amount = 100,
            AccountId = a1.Id
        );
        insert opp;
        assertPipeline(a1.Id, 100);

        opp.Amount = 250;
        update opp;
        assertPipeline(a1.Id, 250);

        opp.AccountId = a2.Id;
        update opp;
        assertPipeline(a1.Id, 0);
        assertPipeline(a2.Id, 250);

        delete opp;
        assertPipeline(a2.Id, 0);

        undelete opp;
        assertPipeline(a2.Id, 250);

        opp.StageName = 'Closed Won';
        update opp;
        assertPipeline(a2.Id, 0);
    }

    @IsTest
    static void bulkMoreThanTwoHundredIsSafe() {
        Account a = new Account(Name = 'Bulk Rollup');
        insert a;

        List<Opportunity> opps = new List<Opportunity>();
        for (Integer i = 0; i < 250; i++) {
            opps.add(new Opportunity(
                Name = 'Bulk ' + i,
                StageName = 'Prospecting',
                CloseDate = Date.today().addDays(30),
                Amount = 10,
                AccountId = a.Id
            ));
        }

        Test.startTest();
        Integer queriesBefore = Limits.getQueries();
        Integer dmlBefore = Limits.getDmlStatements();
        insert opps;
        Integer queryDelta = Limits.getQueries() - queriesBefore;
        Integer dmlDelta = Limits.getDmlStatements() - dmlBefore;
        Test.stopTest();

        System.assert(queryDelta <= 2, 'Rollup should use aggregate query and Account query only.');
        System.assert(dmlDelta <= 2, 'One insert for opportunities and one Account update expected.');
        assertPipeline(a.Id, 2500);
    }

    private static void assertPipeline(Id accountId, Decimal expected) {
        Account a = [
            SELECT Open_Pipeline__c
            FROM Account
            WHERE Id = :accountId
        ];
        System.assertEquals(expected, a.Open_Pipeline__c);
    }
}
```
