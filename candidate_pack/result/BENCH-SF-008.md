# BENCH-SF-008 - LDV Batch Apex for Open Tasks Owned by Inactive Users

## 1. Batch class

```apex
public with sharing class ReassignInactiveOwnerTasksBatch
    implements Database.Batchable<SObject>, Database.Stateful {

    private final Id targetQueueId;
    private Integer successCount = 0;
    private Integer failureCount = 0;

    public ReassignInactiveOwnerTasksBatch(Id targetQueueId) {
        if (targetQueueId == null) {
            throw new IllegalArgumentException('targetQueueId is required');
        }
        this.targetQueueId = targetQueueId;
    }

    public Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator([
            SELECT Id, OwnerId
            FROM Task
            WHERE IsClosed = false
            AND OwnerId IN (SELECT Id FROM User WHERE IsActive = false)
        ]);
    }

    public void execute(Database.BatchableContext bc, List<Task> scope) {
        List<Task> updates = new List<Task>();
        for (Task t : scope) {
            updates.add(new Task(Id = t.Id, OwnerId = targetQueueId));
        }

        Database.SaveResult[] results = Database.update(updates, false);
        List<Task_Reassignment_Error__c> errors = new List<Task_Reassignment_Error__c>();

        for (Integer i = 0; i < results.size(); i++) {
            if (results[i].isSuccess()) {
                successCount++;
                continue;
            }

            failureCount++;
            String message = results[i].getErrors().isEmpty()
                ? 'Unknown error'
                : results[i].getErrors()[0].getMessage();
            errors.add(new Task_Reassignment_Error__c(
                Task_Id__c = updates[i].Id,
                Message__c = truncate(message, 255),
                Batch_Job_Id__c = bc.getJobId()
            ));
        }

        if (!errors.isEmpty()) {
            Database.insert(errors, false);
        }
    }

    public void finish(Database.BatchableContext bc) {
        insert new Batch_Run_Log__c(
            Async_Job_Id__c = bc.getJobId(),
            Job_Name__c = 'ReassignInactiveOwnerTasksBatch',
            Success_Count__c = successCount,
            Failure_Count__c = failureCount
        );
    }

    private static String truncate(String value, Integer maxLength) {
        if (value == null || value.length() <= maxLength) {
            return value;
        }
        return value.substring(0, maxLength);
    }
}
```

## 2. Scheduler / execution

```apex
public with sharing class ReassignInactiveOwnerTasksScheduler implements Schedulable {
    public void execute(SchedulableContext sc) {
        Id queueId = TaskReassignmentSettings.getQueueId();
        Database.executeBatch(new ReassignInactiveOwnerTasksBatch(queueId), 200);
    }
}

public with sharing class TaskReassignmentSettings {
    public static Id getQueueId() {
        Task_Reassignment_Config__mdt config = [
            SELECT Target_Queue_Id__c
            FROM Task_Reassignment_Config__mdt
            WHERE DeveloperName = 'Default'
            LIMIT 1
        ];
        return (Id) config.Target_Queue_Id__c;
    }
}
```

Manual execution:

```apex
Database.executeBatch(new ReassignInactiveOwnerTasksBatch('00Gxxxxxxxxxxxx'), 200);
```

## 3. Test class

```apex
@IsTest
private class ReassignInactiveOwnerTasksBatchTest {
    @IsTest
    static void reassignsOpenTasksOwnedByInactiveUsers() {
        Group queue = new Group(Name = 'Task Rescue Queue', Type = 'Queue');
        insert queue;
        insert new QueueSobject(QueueId = queue.Id, SobjectType = 'Task');

        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User inactiveUser = new User(
            Alias = 'inact',
            Email = 'inactive@example.com',
            EmailEncodingKey = 'UTF-8',
            LastName = 'Inactive',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            ProfileId = p.Id,
            TimeZoneSidKey = 'America/Los_Angeles',
            UserName = 'inactive-' + System.currentTimeMillis() + '@example.com'
        );
        insert inactiveUser;
        inactiveUser.IsActive = false;
        update inactiveUser;

        insert new Task(
            Subject = 'Needs reassignment',
            Status = 'Not Started',
            OwnerId = inactiveUser.Id
        );

        Test.startTest();
        Database.executeBatch(new ReassignInactiveOwnerTasksBatch(queue.Id), 50);
        Test.stopTest();

        Task reassigned = [SELECT OwnerId FROM Task WHERE Subject = 'Needs reassignment' LIMIT 1];
        System.assertEquals(queue.Id, reassigned.OwnerId);
    }
}
```

If the org/test context does not permit creating or deactivating a User, keep the query logic in a selector with `@TestVisible` inactive-owner injection and cover the batch reassignment path with injected IDs.

## 4. LDV and operations considerations

- Use `IsClosed = false` instead of only `Status != 'Completed'` because it is more semantically aligned with open task status categories.
- Keep scope size at 100-500 depending on sharing rules, validation, and lock behavior.
- Avoid a monolithic list of inactive User IDs in memory for large orgs; prefer the semi-join query.
- Use partial success so one bad Task does not abort the whole batch.
- Track failures in a custom log object and monitor the AsyncApexJob plus failure count.
- Run during low-activity windows and schedule repeat runs; already reassigned Tasks naturally fall out of the query.
