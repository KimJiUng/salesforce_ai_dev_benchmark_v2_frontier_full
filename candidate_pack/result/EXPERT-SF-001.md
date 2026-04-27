# EXPERT-SF-001 - Enterprise Quote-to-Cash Salesforce Architecture

## 1. Architecture decision record

Decision:

- Salesforce is the system of engagement for quote-to-cash workflow, customer-facing subscription visibility, cases, entitlement checks, and partner collaboration.
- ERP remains the system of record for invoices, payments, tax, final revenue accounting, and finance close.
- Integration is asynchronous and idempotent by default using outbox/inbox records, platform events where appropriate, and replayable logs.

Context:

- 800 internal users, 3,500 partner users, and 80 finance users.
- 30M historical invoices, 12M subscription line history, 90M usage events/year.
- Existing sharing recalculation already takes hours.
- Previous pilot locked Account and Contract records during quarter close.

Consequences:

- Salesforce stores operational summaries and exceptions, not every finance transaction as mutable standard-object records.
- Rollups are split into real-time, near-real-time, and batch reconciliation paths.
- Partner access is modeled explicitly through Experience Cloud sharing and minimum DTOs.

## 2. Data, integration, sharing, LDV, and operations design

Data model:

- Standard: Account, Contact, Opportunity, Quote, Contract, Asset, Entitlement, Case.
- Custom: `Subscription__c`, `Subscription_Line__c`, `Integration_Message__c`, `Billing_Snapshot__c`, `Usage_Summary__c`.
- Historical invoices: external object or Big Object unless operational editing is required.
- Usage events: external data lake/ERP remains source; Salesforce stores aggregates by Account/Product/Period.

Integration:

- Salesforce to ERP: outbox `Integration_Message__c` with idempotency key, payload hash, attempt count, status, next retry, external ID.
- ERP to Salesforce: inbound API or platform event lands in inbox table first, then async workers update operational objects.
- Named Credentials for all callouts.
- No trigger callouts.
- Reconciliation jobs compare Salesforce operational state with ERP authoritative records.

Sharing:

- Account private or controlled by enterprise territory/account teams.
- Partner users see only their Accounts, Quotes, Assets, and Cases via Experience Cloud account relationship/sharing sets.
- Billing Ops gets elevated permission sets; Sales gets Account-scoped subscription summaries.
- Restriction/scoping rules for EU/APAC residency and region-specific visibility.

LDV:

- Index `Status__c`, date fields, external IDs, and region partition fields.
- Use async summary objects for ARR, open pipeline, active assets, unpaid invoice totals.
- Avoid synchronous Account updates during high-volume invoice sync.
- Use skinny/custom indexes only after query-plan review.

Async and locking:

- Account rollups update only when values change.
- High-value strategic Accounts can get near-real-time Queueable rollups.
- General Accounts use staged requests and scheduled reconciliation.
- Avoid updating Account/Contract in ERP sync transactions; write integration status to message records first.

## 3. Account rollup classification

Real-time or near-real-time:

- Strategic Account open pipeline: within 15 minutes using staged rollup request + Queueable.
- Active entitlements needed at Case creation: query selective current entitlement records; avoid recalculating Account.

Async/batch:

- ARR summary: event-driven or scheduled summary updates.
- Active assets count: async rollup, not Case trigger.
- Unpaid invoices: ERP-owned, synced as periodic summary.
- Historical invoice totals: external/reporting layer, not trigger-maintained.

## 4. Partner Experience Cloud security model

- Use `with sharing`/`inherited sharing` Apex and user-mode SOQL for community-facing controllers.
- Return DTOs that expose only fields needed by the UI.
- Avoid exposing ContentDocument IDs unless navigation/download is required and access is verified.
- Use permission sets for role capability and sharing sets/account relationships for record scope.
- Test with real Experience Cloud user profiles/permission sets in UAT.

## 5. Delivery roadmap

Phase 1: 0-6 months

- Establish core Account/Opportunity/Quote/Contract/Subscription operational model.
- Build ERP outbox/inbox integration with idempotency and logging.
- Launch partner-safe quote/case/asset visibility.
- Implement minimal rollup summary objects for ARR/open pipeline/unpaid invoice summary.
- Migrate only active subscriptions and current operational data.

Phase 2

- Expand subscription line history and entitlement automation.
- Add reconciliation dashboards and exception work queues.
- Harden data residency partitions and regional policies.
- Package/refactor trigger frameworks.

Phase 3

- Bring in usage summaries and advanced analytics.
- Add self-service billing summaries for partners where legally allowed.
- Optimize LDV indexes, archiving, and data retention.

## 6. Migration strategy

- Load master data first: Accounts, Contacts, Products.
- Load active Contracts/Subscriptions/Assets next.
- Load operational summaries and external IDs.
- Keep historical invoice detail in ERP/data lake; expose via external object or analytics.
- Run dual-write/read-only validation period before cutover.
- Reconcile counts, totals, and sample records by region.

## 7. Observability, testing, and deployment

- Central logging object for integration and async rollups.
- Dashboards for failed messages, retry age, oldest pending, lock failures, and reconciliation drift.
- Contract tests for ERP payloads and idempotency behavior.
- Load tests for bulk imports, territory changes, and quarter-close sync.
- Deploy in layers: foundation metadata, integration framework, domain objects, UI, activation.

## 8. Risks, mitigations, and anti-patterns

Risks:

- Sharing recalculation can block releases. Mitigation: private defaults, minimal criteria-based sharing, partner-specific access patterns.
- Account locking during invoice sync. Mitigation: write summaries async and skip unchanged updates.
- ERP duplicate orders. Mitigation: external IDs, idempotency keys, payload hashes.
- Partner data leakage. Mitigation: least-data DTOs, user-mode queries, community user tests.

Anti-patterns:

- Calling ERP directly from triggers.
- Storing 90M usage events/year as standard Salesforce records.
- Synchronous Account rollups for every financial event.
- One unmanaged trigger framework per team.
- Tests relying on production data or partner-visible assumptions.
