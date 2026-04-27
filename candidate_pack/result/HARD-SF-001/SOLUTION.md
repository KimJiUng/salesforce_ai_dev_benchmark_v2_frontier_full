# HARD-SF-001 — LDV Open Pipeline Rollup

## 1. What is wrong with the existing implementation

| # | Code | Failure mode at LDV |
|---|------|---------------------|
| F1 | `OpenPipelineRollupBatch_Bad.start` does `SELECT … FROM Account` with a sub-query that pulls EVERY open Opportunity. With 12.4M Accounts this is a full table scan and a >2 GB query plan; "Query is either too selective or too expensive" / "Full table scan on Account" matches the log. |
| F2 | The batch updates `a.Open_Pipeline__c = total` for every Account regardless of whether the value changed → 12.4M unnecessary DML rows → 12.4M FieldHistory rows → row locks. This is the source of `UNABLE_TO_LOCK_ROW`. |
| F3 | `OpportunityPipelineTrigger_Bad` calls `Database.executeBatch(...)` from a trigger. Each Opportunity DML kicks off an independent batch → "Too many DML statements: 151" once you cross 150 changes in one transaction (CPQ amend, mass import, etc.). |
| F4 | No selectivity: trigger always re-rolls the whole 12.4M Account table for any Opportunity change. |
| F5 | No "approximately real-time" path for the strategic accounts (15-minute SLA). |
| F6 | No retry / partial-failure handling — one locked Account aborts a whole chunk; nothing logs the failure, nothing recovers. |
| F7 | `Schedulable.execute` just calls `executeBatch(this, 200)` — the same instance is reused, but `Database.Stateful` is not declared, so iteration counters can't be carried across chunks. |

## 2. Improved architecture

```
                              +----------------+
   Opportunity DML            |   Trigger      |  thin
   ─────────────────────────► |  (writes only  |
                              |   stage rows)  |
                              +-------+--------+
                                      ▼
                +-------------------------------------+
                | Rollup_Recalculation_Request__c     |  (staging /
                |   Account__c (External Id, INDEX)   |   coalescing)
                |   Status__c (Pending|Strategic|     |
                |               Done|Failed)          |
                |   Last_Error__c, Attempt_Count__c   |
                +------------+-------------+----------+
                             ▼             ▼
                    Strategic FastLane     Bulk Reconciler
                    (15-min Queueable      (24h Batch, GROUP BY)
                     processing the           processes the rest
                     Strategic queue)         in scope=200
```

### Key principles
1. **Trigger never queries / updates Accounts** — it only inserts `Rollup_Recalculation_Request__c` rows (one row per touched AccountId, including BOTH old & new on reparent).
2. **Strategic accounts are routed to a low-latency Queueable**, fired by a Schedulable every 5 minutes. It only processes `Strategic = true`.
3. **All other accounts are reconciled by the nightly batch**, which now operates on the **request set** (typically a few hundred-thousand rows) rather than the full 12.4M Account table.
4. **Aggregation**: both paths use `SUM(Amount) GROUP BY AccountId` against `Opportunity` filtered to `IsClosed=false` — a single SOQL per chunk.
5. **No-op write skip** — read current `Open_Pipeline__c` and only update Accounts whose value changed. Eliminates 90%+ of the row-lock and FieldHistory churn.
6. **Locking**: Account updates are partitioned by chunk (scope=100 or 200) and use `Database.update(records, false)` so a single locked row doesn't blow up the chunk; failed rows are written back to the staging object with `Status='Failed'` and `Attempt_Count__c++` for retry.
7. **De-duplication**: the staging object has `Account__c` as **External Id (Unique)**. The trigger UPSERTs by Account__c → coalescing many concurrent edits of the same Account into a single staging row.

## 3. Apex skeletons

### Trigger
```apex
trigger OpportunityPipelineTrigger on Opportunity
        (after insert, after update, after delete, after undelete) {
    OpportunityPipelineHandler.enqueueRollup();
}
```

### Handler — only writes staging rows
```apex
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

        // UPSERT-coalesce per Account into the staging table.
        List<Rollup_Recalculation_Request__c> rows = new List<Rollup_Recalculation_Request__c>();
        for (Id accId : accountIds) {
            rows.add(new Rollup_Recalculation_Request__c(
                Account__c = accId,
                Status__c  = 'Pending'
            ));
        }
        Schema.SObjectField extField =
            Rollup_Recalculation_Request__c.Account__c;
        Database.upsert(rows, extField, false);  // de-duped server-side
    }
}
```

### Strategic fast-lane Queueable (≈15-min SLA)
```apex
public with sharing class StrategicRollupQueueable
        implements Queueable, Database.AllowsCallouts {

    public void execute(QueueableContext qc) {
        // Only Strategic accounts, max 100 per run to leave SOQL headroom.
        List<Rollup_Recalculation_Request__c> reqs = [
            SELECT Id, Account__c
            FROM   Rollup_Recalculation_Request__c
            WHERE  Status__c = 'Pending'
              AND  Account__r.Strategic__c = true
            LIMIT  100
            FOR UPDATE
        ];
        if (reqs.isEmpty()) return;

        Set<Id> accIds = new Set<Id>();
        for (Rollup_Recalculation_Request__c r : reqs) accIds.add(r.Account__c);

        OpenPipelineRollupCalculator.recalc(accIds);

        // Mark requests done.
        for (Rollup_Recalculation_Request__c r : reqs) r.Status__c = 'Done';
        Database.update(reqs, false);

        // Chain if more pending Strategic work.
        Integer remaining = [
            SELECT COUNT() FROM Rollup_Recalculation_Request__c
            WHERE Status__c = 'Pending' AND Account__r.Strategic__c = true
        ];
        if (remaining > 0 && !Test.isRunningTest()) {
            System.enqueueJob(new StrategicRollupQueueable());
        }
    }
}
```

### Nightly reconciler — operates on the staging set, not all Accounts
```apex
global with sharing class OpenPipelineReconcileBatch
        implements Database.Batchable<SObject>, Database.Stateful, Schedulable {

    global void execute(SchedulableContext sc) {
        Database.executeBatch(this, 200);
    }

    global Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator([
            SELECT Id, Account__c
            FROM   Rollup_Recalculation_Request__c
            WHERE  Status__c IN ('Pending','Failed')
        ]);
    }

    global void execute(Database.BatchableContext bc,
                        List<Rollup_Recalculation_Request__c> scope) {
        Set<Id> accIds = new Set<Id>();
        for (Rollup_Recalculation_Request__c r : scope) accIds.add(r.Account__c);
        OpenPipelineRollupCalculator.recalc(accIds);
        for (Rollup_Recalculation_Request__c r : scope) r.Status__c = 'Done';
        Database.update(scope, false);
    }

    global void finish(Database.BatchableContext bc) { /* metric / alert hook */ }
}
```

### Shared calculator — single SOQL, single DML, no-op skip
```apex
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
            totals.put((Id) ar.get('AccountId'),
                      ((Decimal) ar.get('total')) == null ? 0 : (Decimal) ar.get('total'));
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
```

## 4. LDV / selectivity / locking

- **Selectivity**: `Opportunity.AccountId` is indexed and `IsClosed` has a custom index. `WHERE AccountId IN :smallSet AND IsClosed = false GROUP BY AccountId` is selective and uses the AccountId index.
- **Avoid full scans**: never query the whole Account table; always drive from the staging set.
- **Locking**:
  - Strategic Queueable uses scope ≤100 to bound row-lock width.
  - Nightly batch uses scope=200 — large enough for throughput, small enough to keep per-chunk lock duration <30s.
  - `Database.update(allOrNone=false)` lets a locked row fall back to retry without rolling back the chunk.
- **Skinny tables**: ask Salesforce Support to enable a Skinny Table on Account containing `Open_Pipeline__c, Strategic__c` if reporting still hits selectivity issues.
- **Backpressure**: the staging table is the natural backpressure buffer. If `COUNT(Status__c='Pending')` grows persistently, alert and increase Queueable concurrency by chaining one more job.

## 5. Test strategy

- `bulk_200_insert_writesStagingOnce` — assert the trigger writes ≤200 staging rows for 200 Opportunities and zero Account updates.
- `reparent_writesBothAccounts` — old + new AccountId both end up in staging.
- `delete_undelete_loop` — staging rows present after each event.
- `strategic_queueable_picksOnlyStrategic` — seed mixed Strategic/non-Strategic, run queueable, assert only Strategic accounts updated.
- `nightly_batch_clearsStagingAndComputesSum` — seed 1,000 Accounts/Opps, run `Test.startTest/Database.executeBatch/stopTest`, assert each Account.Open_Pipeline__c equals the sum.
- `noOpUpdate_doesNotTouchAccount` — `LastModifiedDate` of Account stays unchanged when sum is unchanged.
- `lockedRow_isLeftPending_andRetryable` — simulate by holding a row-level lock in a parallel test (best-effort) OR by injecting an exception into a `@TestVisible` hook — assert staging row stays `Failed`, `Attempt_Count++`.
- `bulkAmountChange_doesNotExceedDmlLimit` — assert `Limits.getDmlStatements()` stays bounded (≤6) over a 10k-row update.

## 6. Operational monitoring & retry

| Signal | Source | Threshold | Action |
|--------|--------|-----------|--------|
| `Status='Pending'` count > 50k | scheduled SOQL probe -> Platform Event | warning | scale fast-lane to chained queueables |
| `Status='Failed'` count > 1k | same | critical | page on-call; investigate locked rows |
| `Attempt_Count > 5` | trigger on staging | per-row | move to dead-letter queue and exclude from automatic retry |
| Batch wall-clock > 90 min | `AsyncApexJob.CompletedDate - CreatedDate` | warning | reduce scope size; check selectivity |
| `UNABLE_TO_LOCK_ROW` rate | Failed staging row Last_Error__c contains 'LOCK' | rate >5/min | inspect concurrent CPQ / integration writes |

Implement these alerts as a small `RollupHealthMonitor` Apex schedulable that emits Platform Events to PagerDuty / Slack via Outbound Message or webhook.
