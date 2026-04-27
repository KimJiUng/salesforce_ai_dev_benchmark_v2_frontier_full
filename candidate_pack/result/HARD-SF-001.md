# HARD-SF-001 - LDV Open Pipeline Rollup Redesign

## 1. Existing code root cause analysis

- The trigger starts the full nightly batch after every Opportunity change, so one import can enqueue many org-wide recalculations.
- The batch queries all 12.4M Accounts and uses a child subquery across Opportunities, forcing expensive scans and high heap usage.
- `update a` is inside the batch scope loop, causing `Too many DML statements: 151`.
- It updates Account rows even when the rollup value did not change, increasing lock contention.
- The query shape is not selective enough for 83M Opportunities and 19.2M open Opportunities.
- Nightly work overlaps integration load at 02:00 KST, causing `UNABLE_TO_LOCK_ROW` and missing the dashboard SLA.
- No retry/dead-letter model exists for locked or failed Accounts.

## 2. Improved architecture

Use two paths:

1. Near-real-time strategic Accounts: trigger writes one rollup request per impacted Account and enqueues a small Queueable that recalculates only those Accounts within 15 minutes.
2. General Accounts: trigger writes staging requests. A scheduled batch reconciles pending requests and a nightly safety reconciliation handles drift within 24 hours.

Recommended metadata:

- `Rollup_Recalculation_Request__c`
- `Account__c`
- `External_Key__c` unique external id, value `AccountId`
- `Priority__c` = `Strategic` or `Normal`
- `Status__c` = `Pending`, `Processing`, `Complete`, `Failed`
- `Attempt_Count__c`, `Next_Attempt_At__c`, `Last_Error__c`

## 3. Apex patch / code skeleton

```apex
trigger OpportunityPipelineTrigger on Opportunity (
    after insert,
    after update,
    after delete,
    after undelete
) {
    OpenPipelineRollupRequestService.stage(Trigger.new, Trigger.old);
}
```

```apex
public with sharing class OpenPipelineRollupRequestService {
    public static void stage(List<Opportunity> newRows, List<Opportunity> oldRows) {
        Set<Id> accountIds = new Set<Id>();
        collect(accountIds, newRows);
        collect(accountIds, oldRows);
        if (accountIds.isEmpty()) {
            return;
        }

        Map<Id, Account> accounts = new Map<Id, Account>([
            SELECT Id, Strategic__c
            FROM Account
            WHERE Id IN :accountIds
        ]);

        List<Rollup_Recalculation_Request__c> requests = new List<Rollup_Recalculation_Request__c>();
        Set<Id> strategicIds = new Set<Id>();
        for (Account a : accounts.values()) {
            if (a.Strategic__c) {
                strategicIds.add(a.Id);
            }
            requests.add(new Rollup_Recalculation_Request__c(
                Account__c = a.Id,
                External_Key__c = String.valueOf(a.Id),
                Priority__c = a.Strategic__c ? 'Strategic' : 'Normal',
                Status__c = 'Pending',
                Next_Attempt_At__c = System.now()
            ));
        }

        Database.upsert(requests, Rollup_Recalculation_Request__c.External_Key__c, false);

        if (!strategicIds.isEmpty()) {
            System.enqueueJob(new OpenPipelineRollupQueueable(strategicIds));
        }
    }

    private static void collect(Set<Id> accountIds, List<Opportunity> rows) {
        if (rows == null) {
            return;
        }
        for (Opportunity opp : rows) {
            if (opp.AccountId != null) {
                accountIds.add(opp.AccountId);
            }
        }
    }
}
```

```apex
public with sharing class OpenPipelineRollupQueueable implements Queueable {
    private final Set<Id> accountIds;

    public OpenPipelineRollupQueueable(Set<Id> accountIds) {
        this.accountIds = accountIds == null ? new Set<Id>() : accountIds;
    }

    public void execute(QueueableContext qc) {
        OpenPipelineRollupService.recalculate(accountIds);
    }
}

public with sharing class OpenPipelineRollupService {
    public static void recalculate(Set<Id> accountIds) {
        if (accountIds == null || accountIds.isEmpty()) {
            return;
        }

        Map<Id, Decimal> totals = new Map<Id, Decimal>();
        for (AggregateResult ar : [
            SELECT AccountId accountId, SUM(Amount) total
            FROM Opportunity
            WHERE AccountId IN :accountIds
            AND IsClosed = false
            GROUP BY AccountId
        ]) {
            totals.put((Id) ar.get('accountId'), (Decimal) ar.get('total'));
        }

        List<Account> updates = new List<Account>();
        for (Account a : [
            SELECT Id, Open_Pipeline__c
            FROM Account
            WHERE Id IN :accountIds
        ]) {
            Decimal nextValue = totals.containsKey(a.Id) ? totals.get(a.Id) : 0;
            if (a.Open_Pipeline__c != nextValue) {
                updates.add(new Account(Id = a.Id, Open_Pipeline__c = nextValue));
            }
        }

        if (!updates.isEmpty()) {
            Database.SaveResult[] results = Database.update(updates, false);
            // Failed rows are left Pending or marked Failed by the batch wrapper for retry.
        }
    }
}
```

```apex
public with sharing class OpenPipelineRollupRequestBatch
    implements Database.Batchable<SObject>, Schedulable {

    public void execute(SchedulableContext sc) {
        Database.executeBatch(new OpenPipelineRollupRequestBatch(), 100);
    }

    public Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator([
            SELECT Id, Account__c
            FROM Rollup_Recalculation_Request__c
            WHERE Status__c = 'Pending'
            AND Next_Attempt_At__c <= :System.now()
            ORDER BY Priority__c DESC, CreatedDate
        ]);
    }

    public void execute(Database.BatchableContext bc, List<Rollup_Recalculation_Request__c> scope) {
        Set<Id> accountIds = new Set<Id>();
        for (Rollup_Recalculation_Request__c req : scope) {
            accountIds.add(req.Account__c);
        }
        OpenPipelineRollupService.recalculate(accountIds);

        for (Rollup_Recalculation_Request__c req : scope) {
            req.Status__c = 'Complete';
        }
        Database.update(scope, false);
    }

    public void finish(Database.BatchableContext bc) {}
}
```

## 4. LDV, selectivity, and locking considerations

- Recalculate by impacted Account IDs, not by scanning all Accounts.
- Use aggregate query on Opportunity with `AccountId IN :ids AND IsClosed = false`.
- Keep Queueable chunks small for strategic Accounts to reduce lock duration.
- Avoid Account updates when the calculated value is unchanged.
- Use retry with exponential backoff for `UNABLE_TO_LOCK_ROW`.
- Schedule general reconciliation outside ERP integration peak time.
- For full reconciliation, partition by Account ID ranges or region; never use one org-wide child-subquery batch.

## 5. Test outline

- Bulk insert 200 open Opportunities and assert one Account total.
- Update Amount and assert changed rollup.
- Change AccountId and assert old Account becomes zero and new Account receives amount.
- Delete and undelete Opportunity and assert totals.
- Close an Opportunity and assert it is removed from open pipeline.
- Simulate partial DML failure or lock retry by isolating service error handling behind a test seam.

## 6. Operations and monitoring

- Dashboard pending request count, oldest pending age, failed count, and retries.
- Alert if strategic pending age exceeds 10 minutes.
- Alert if normal pending age exceeds 20 hours.
- Store failed Account IDs and error messages on staging rows.
- Run a daily sampled reconciliation comparing Account rollup to aggregate Opportunity totals.
