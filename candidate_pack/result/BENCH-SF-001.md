# BENCH-SF-001 - Apex Trigger/Handler

## 1. Trigger

```apex
trigger CaseEscalationTrigger on Case (after insert, after update) {
    CaseEscalationHandler.handleAfter(Trigger.new, Trigger.oldMap, Trigger.isInsert, Trigger.isUpdate);
}
```

## 2. Handler/service class

```apex
public with sharing class CaseEscalationHandler {
    public static void handleAfter(
        List<Case> newRows,
        Map<Id, Case> oldMap,
        Boolean isInsert,
        Boolean isUpdate
    ) {
        if (newRows == null || newRows.isEmpty()) {
            return;
        }

        List<Task> tasks = new List<Task>();
        Map<Id, Account> accountsToUpdate = new Map<Id, Account>();

        for (Case c : newRows) {
            if (!shouldProcess(c, oldMap, isInsert, isUpdate)) {
                continue;
            }

            if (c.AccountId != null) {
                accountsToUpdate.put(c.AccountId, new Account(
                    Id = c.AccountId,
                    Last_Escalated_Case_Date__c = Date.today()
                ));
            }

            tasks.add(new Task(
                Subject = 'Follow up escalated case',
                WhatId = c.Id,
                OwnerId = c.OwnerId,
                ActivityDate = Date.today().addDays(1),
                Status = 'Not Started',
                Priority = 'Normal'
            ));
        }

        if (!accountsToUpdate.isEmpty()) {
            update accountsToUpdate.values();
        }
        if (!tasks.isEmpty()) {
            insert tasks;
        }
    }

    private static Boolean shouldProcess(
        Case c,
        Map<Id, Case> oldMap,
        Boolean isInsert,
        Boolean isUpdate
    ) {
        if (c.Status != 'Escalated' || c.Priority != 'High') {
            return false;
        }
        if (isInsert) {
            return true;
        }
        if (isUpdate) {
            Case oldCase = oldMap == null ? null : oldMap.get(c.Id);
            return oldCase != null && oldCase.Status != 'Escalated';
        }
        return false;
    }
}
```

## 3. Test class

```apex
@IsTest
private class CaseEscalationHandlerTest {
    @IsTest
    static void insertCreatesTasksAndUpdatesAccounts() {
        Account a = new Account(Name = 'Acme');
        insert a;

        Case c = new Case(
            Subject = 'Production issue',
            Status = 'Escalated',
            Priority = 'High',
            AccountId = a.Id,
            Origin = 'Phone'
        );

        Test.startTest();
        insert c;
        Test.stopTest();

        Account refreshed = [
            SELECT Last_Escalated_Case_Date__c
            FROM Account
            WHERE Id = :a.Id
        ];
        System.assertEquals(Date.today(), refreshed.Last_Escalated_Case_Date__c);

        Task t = [
            SELECT Subject, WhatId, OwnerId, ActivityDate
            FROM Task
            WHERE WhatId = :c.Id
            LIMIT 1
        ];
        System.assertEquals('Follow up escalated case', t.Subject);
        System.assertEquals(c.Id, t.WhatId);
        System.assertEquals(c.OwnerId, t.OwnerId);
        System.assertEquals(Date.today().addDays(1), t.ActivityDate);
    }

    @IsTest
    static void updateOnlyProcessesStatusTransitionToEscalated() {
        Account a = new Account(Name = 'Transition Account');
        insert a;
        Case c = new Case(
            Subject = 'Needs escalation later',
            Status = 'New',
            Priority = 'High',
            AccountId = a.Id,
            Origin = 'Web'
        );
        insert c;

        Test.startTest();
        c.Status = 'Escalated';
        update c;
        c.Subject = 'No second task';
        update c;
        Test.stopTest();

        System.assertEquals(1, [
            SELECT count()
            FROM Task
            WHERE WhatId = :c.Id
        ]);
    }

    @IsTest
    static void ignoresNonMatchingRows() {
        Account a = new Account(Name = 'Ignore Account');
        insert a;

        insert new List<Case>{
            new Case(Subject = 'Low priority', Status = 'Escalated', Priority = 'Low', AccountId = a.Id, Origin = 'Phone'),
            new Case(Subject = 'Not escalated', Status = 'New', Priority = 'High', AccountId = a.Id, Origin = 'Phone')
        };

        System.assertEquals(0, [SELECT count() FROM Task]);
    }

    @IsTest
    static void bulkInsertIsGovernorSafe() {
        Account a = new Account(Name = 'Bulk Account');
        insert a;

        List<Case> cases = new List<Case>();
        for (Integer i = 0; i < 200; i++) {
            cases.add(new Case(
                Subject = 'Bulk ' + i,
                Status = 'Escalated',
                Priority = 'High',
                AccountId = a.Id,
                Origin = 'Phone'
            ));
        }

        Test.startTest();
        insert cases;
        Test.stopTest();

        System.assertEquals(200, [SELECT count() FROM Task WHERE WhatId IN :cases]);
        Account refreshed = [
            SELECT Last_Escalated_Case_Date__c
            FROM Account
            WHERE Id = :a.Id
        ];
        System.assertEquals(Date.today(), refreshed.Last_Escalated_Case_Date__c);
    }
}
```

## 4. Notes

- Trigger body delegates immediately to a handler.
- SOQL is not needed because all required Case fields are in trigger context.
- Account updates are de-duplicated by `AccountId`.
- Task insert and Account update happen once per transaction, outside loops.
- Update logic intentionally requires a Status transition into `Escalated`; changing Priority after the Case is already escalated does not create a follow-up task.
