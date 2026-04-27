# BENCH-SF-008 — Inactive-Owner Task Reassignment Batch

## Files
- `InactiveOwnerTaskReassignBatch.cls` — `Database.Batchable` + `Schedulable`
- `InactiveOwnerTaskReassignScheduler.cls` — convenience wrapper
- `InactiveOwnerTaskReassignBatchTest.cls`

Custom metadata assumed: `Task_Reassign_Config__mdt.Default.Queue_DeveloperName__c` (Text). Custom log object assumed: `Reassign_Failure__c` with `Source_Id__c (Text 18)` and `Error__c (Long Text 255)`.

## Run
```apex
// On demand (explicit Queue):
Database.executeBatch(new InactiveOwnerTaskReassignBatch(queueId), 200);

// Scheduled hourly:
System.schedule('Reassign Inactive Tasks Hourly',
                '0 0 * * * ?',
                new InactiveOwnerTaskReassignScheduler());
```

## LDV / operational considerations
1. **Selectivity** — the QueryLocator is `WHERE OwnerId IN :inactiveUserIds AND Status != 'Completed'`. We pre-resolve inactive users (typically a small set: <5% of org users) so the optimizer can use the `Task.OwnerId` index. Combining `Owner.IsActive = false` directly in the SOQL would force a non-selective User join across the whole Task table.
2. **Scope size** — 200 is the default and is appropriate for `Task` since it has many integration triggers and FieldHistory; lowering to 100 if you observe CPU spikes.
3. **Partial failure** — `Database.update(scope, false)` ensures one failing Task does not roll back the chunk. Failures are logged in `Reassign_Failure__c` for investigation, and `Database.Stateful` counters expose totals in `finish`.
4. **Idempotency** — re-runs are safe: any Task already on the Queue still has Owner = Queue Id, but `Owner.IsActive` is `null` for Queues, so it is no longer in the scope (because the inactive-user pre-fetch returns User Ids only).
5. **Locking** — Tasks are typically not contended; if `WhatId` triggers cascade rollups, consider using `Database.Stateful` chunked retries on `UNABLE_TO_LOCK_ROW`.
6. **Inactive-user limits** — `inactiveUsers()` is capped at 50,000; if your org exceeds that, use a windowed approach: another batch that reads inactive User Ids in chunks and enqueues a child batch per chunk. The scheduler can then drive both.
7. **Limits.getQueries / DML** — `start` issues 2 SOQL (config + inactive users), `execute` issues 2 DML (`update tasks`, optional `insert failures`); per-record cost is bounded.

## Test strategy notes
Salesforce generally disallows `Database.update(user.IsActive=false)` mid-test; you also can't pre-create inactive users in `@TestSetup` reliably. The tests therefore:
- exercise `execute` with hand-built scopes (the meaningful business logic),
- assert the Queue assignment and processed/failed counters,
- assert that misconfigured runs throw clearly,
- and verify that `start` with no inactive users returns an empty locator (the recommended guard for fresh orgs/scratch orgs).

For full coverage in CI, mock `inactiveUsers()` via a `@TestVisible` setter or a thin `IInactiveUserGateway` you can stub.
