# BENCH-SF-007 — Closed Won → ERP integration

## Files
- `OpportunityErpTrigger.trigger`
- `OpportunityErpDispatcher.cls` — selects winners, stamps idempotency seed, enqueues a SINGLE Queueable
- `OpportunityErpSyncQueueable.cls` — performs callouts, chains itself for tails > 95
- `ErpClient.cls` — HTTP client (Named Credential `callout:ERP_NC`), payload, hash
- `OpportunityErpSyncTest.cls` — uses `HttpCalloutMock` for success / timeout / 500 / bulk

## 1. Entry point design
- Trigger is a one-liner.
- `OpportunityErpDispatcher` selects only Opportunities **transitioning** into `Closed Won` (`isInsert` always counts; `isUpdate` requires `prev.StageName != 'Closed Won'`).
- It populates `ERP_External_Id__c = 'OPP-<oppId>'` and sets `ERP_Sync_Status__c = 'Pending'` synchronously **before** the async job enqueue, so any retry uses the same idempotency key.

## 2. Async choice — Queueable
- Trigger cannot callout, so we offload.
- `Queueable` chosen over `@future`:
  - Carries a `List<Id>` (no per-record explosion).
  - Chainable for tails > 95 records (callout governor cap is 100 per execution; we stop at 95 to leave slack for small repeat callouts ERP may force).
  - Allows `Database.AllowsCallouts` and is testable with `HttpCalloutMock` inside `Test.startTest/stopTest`.
- For a sustained 1k+ closures/min surge, switching to a `Database.Batchable` driven by Platform Event subscription would be the next step.

## 3. ERP client + payload
- Payload: `{ opportunityId, accountId, amount, closeDate, productSummary }`.
- Header: `Idempotency-Key: <ERP_External_Id__c>` — ERP guarantees no duplicate order per the contract.
- `ERP_Last_Request_Hash__c` (SHA-256 of payload) lets the worker SKIP a re-callout when the payload is byte-for-byte identical to the last successful one (e.g. retry after a Salesforce-side timeout but ERP committed).

## 4. Failure handling
| HTTP / Exception | Status | Action |
|------------------|--------|--------|
| 2xx | `Sent` | Persist `ERP_External_Id__c` if returned |
| 408 / 429 / 5xx | `Failed` (retryable) | Insert `Integration_Message__c` with `Next_Attempt_At__c = now + 5min`; cron picks it up |
| 4xx (other)     | `Failed` (dead-letter) | `Status__c = 'DeadLetter'` for human triage |
| `CalloutException` (timeout/IO) | `Failed` (retryable) | Same as 5xx; **idempotency key is reused so ERP de-dupes** |

## 5. Bulk-safety
- Trigger does NOT spawn a queueable per record; one queueable carries the full Set<Id>.
- Queueable slices to 95 ids per chain (callout cap = 100).
- Two SOQL + ≤2 DML per execution regardless of size.

## 6. Test coverage
- `closedWonTransition_enqueuesAndSucceeds` — happy path, asserts `Idempotency-Key` header is set.
- `noEnqueue_whenNoTransition` — guards against re-fires.
- `timeout_marksFailed_andLogsRetryable`
- `serverError_isRetryable`
- `bulk_200_transitions_allEnqueued`

## 7. Notes & assumptions
- Custom fields assumed: `Opportunity.ERP_External_Id__c (Text 80, External Id, Unique)`, `Opportunity.ERP_Sync_Status__c (Picklist)`, `Opportunity.ERP_Last_Request_Hash__c (Text 64)`, `Integration_Message__c` per the schema notes.
- A `Schedulable` (e.g. `IntegrationRetryScheduler`) every 5 min would re-pick `Integration_Message__c` rows whose `Next_Attempt_At__c <= NOW` and re-enqueue the worker.
- `with sharing` keeps record-level access enforced (running user must have access to the Opportunity).
