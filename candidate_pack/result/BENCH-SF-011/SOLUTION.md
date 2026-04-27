# BENCH-SF-011 — Subscription Billing Data Model

## 1. Object / field / relationship design

```
Account (std)
  ├─< Subscription__c                        Master-Detail or Lookup(Account)
  │     ├─ Name (autonumber: SUB-{0000})
  │     ├─ Account__c             Lookup(Account)            ← Account roll-up
  │     ├─ Status__c              Picklist (Draft, Active, Suspended, Cancelled, Renewed)
  │     ├─ Start_Date__c          Date
  │     ├─ End_Date__c            Date  (nullable = open-ended / evergreen)
  │     ├─ Next_Renewal_Date__c   Date  (formula or set by automation; INDEXED)
  │     ├─ Billing_Cycle__c       Picklist (Monthly, Quarterly, Annual)
  │     ├─ External_Billing_Id__c Text(80) External Id, Unique
  │     ├─ CurrencyIsoCode        std multi-currency
  │     ├─ Owner Sales User       (sharing pivot)
  │     └─ Last_Sync_Status__c    Picklist (Pending, Sent, Failed, Diverged)
  │
  └─< Subscription_Line__c                   Lookup(Subscription__c, cascade-delete via trigger)
        ├─ Name (autonumber: SL-{00000000})
        ├─ Subscription__c        Lookup(Subscription__c, required), restrict cascade
        ├─ Product2__c            Lookup(Product2)
        ├─ Quantity__c            Number(10,0)
        ├─ Unit_Price__c          Currency(18,2)
        ├─ Amount__c              Roll-up Currency  (or formula = Quantity * Unit_Price)
        ├─ Start_Date__c          Date
        ├─ End_Date__c            Date  (nullable)
        ├─ Status__c              Picklist (Active, Paused, Cancelled)
        ├─ External_Billing_Id__c Text(80) External Id, Unique
        ├─ CurrencyIsoCode        std
        └─ Sync_Hash__c           Text(64)  (SHA-256 of normalized payload)
```

Why Lookup, not Master-Detail, for `Account__c`?
- Account is heavily shared / re-parented; M-D would force the whole subtree to follow the parent's sharing recalculation, making territory changes very expensive (see EXPERT-SF-001 incident notes).
- Use Lookup + a flag-based or **Apex Managed Sharing** model so we can decouple recalculation.

Why Lookup for `Subscription__c → Subscription_Line__c`?
- Lines must follow the Subscription's sharing one-to-one. Master-Detail is acceptable because the parent (Subscription) has a **manageable** sharing graph (Account-rooted, owner-based), and roll-up summary fields on Subscription (Total ARR, Active Line Count) are easier with M-D.
- Recommendation: **Master-Detail Subscription → Subscription_Line** so children always follow the parent.

## 2. Sharing / security model

**Roles:**
- Sales rep — sees only their Account's Subscriptions.
- Billing Ops — sees everything.

**Approach:**
1. **Org-Wide Default**: `Subscription__c = Private`, `Subscription_Line__c = Controlled by Parent`.
2. Sales rep visibility flows through Account ownership / Account team membership: define a **Criteria-based sharing rule** `Subscription__c.Account__c.OwnerId IN (current user's role hierarchy)`, OR simpler: drive from Account team membership using **Apex Managed Sharing** if the criteria is too dynamic.
3. **Billing Ops** — give them a Permission Set with `View All` on `Subscription__c` / `Subscription_Line__c`.
4. **Public Read for billing snapshots only**: if you must expose ARR aggregates broadly, do so via a **separate report-friendly object** (e.g. `Account_ARR_Snapshot__c`) populated by batch — never widen the OWD on the transactional objects.
5. Field-level: hide `External_Billing_Id__c` and `Sync_Hash__c` from Sales reps.

## 3. External Id / Integration design

- `External_Billing_Id__c` (Text 80, External Id, **Unique**) on both objects — lets the integration `upsert` without SELECT-then-update.
- Inbound (ERP → SF):
  - Push or pull via Bulk API 2.0 with `External_Billing_Id__c` as the primary key.
  - Always upsert; never delete — set `Status__c = Cancelled` instead.
- Outbound (SF → ERP):
  - Platform Event `Subscription_Change__e` published from a trigger handler (or change-data-capture) carrying only the IDs that changed; consumer-side worker reads, hashes the payload, and idempotently sends to ERP using `External_Billing_Id__c` as the idempotency key.
- **Conflict resolution**: external system is source of truth for billing fields (`Status__c`, `External_Billing_Id__c`); SF is source of truth for relationships and notes. Document this in an ADR.

## 4. Monthly renewal SOQL example

```sql
-- Daily run, picks up Subscriptions whose Next_Renewal_Date__c falls in
-- the next 30 days. Uses an indexed Date field, not a formula.
SELECT Id, Name, Account__c, Account__r.Name, End_Date__c,
       Next_Renewal_Date__c, Billing_Cycle__c, External_Billing_Id__c
FROM   Subscription__c
WHERE  Status__c IN ('Active','Suspended')
  AND  Next_Renewal_Date__c >= TODAY
  AND  Next_Renewal_Date__c <= NEXT_N_DAYS:30
  AND  Account__r.Owner.IsActive = true   -- skip orphaned-owner records
ORDER BY Next_Renewal_Date__c ASC NULLS LAST
LIMIT 10000
```

For batch, drive a `Database.QueryLocator`:
```sql
SELECT Id FROM Subscription__c
WHERE Status__c = 'Active'
  AND Next_Renewal_Date__c = TODAY
```

## 5. LDV / index / reporting considerations

- **Volume risk**: `Subscription_Line__c` may grow into the multi-millions. Therefore:
  - Custom-index `Subscription__c` (lookup is auto-indexed) and `Status__c` (low cardinality but used in aggregates).
  - Avoid `OR` in SOQL on this object; split queries.
  - For reports/dashboards, use **Big Object** or a Snowflake/Tableau pipeline — do not run cross-object reports across all lines in real time.
- **Account roll-ups** (e.g. ARR, MRR, active-line count):
  - Real-time roll-ups on Account would require triggers on every Line update — unsafe at this volume.
  - Solve with a nightly batch (`AccountSubscriptionRollupBatch`) and a Platform Event for "near-real-time" hot accounts (HARD-SF-001 pattern).
- **Skinny tables / Big Objects**:
  - Use Big Object for **historical** subscription line snapshots (>1M rows kept for >1 year).
  - Skinny tables (Salesforce-managed) on `Subscription__c` if reports show bottlenecks.
- **Selective queries**: ensure all renewal/audit queries filter by an indexed field first. Avoid `LastModifiedDate >= …` as a leading filter at this scale.

## 6. Apex / Flow / Integration boundaries

| Layer | Use it for | Avoid for |
|-------|------------|-----------|
| **Flow** | UX-driven status transitions, simple lifecycle automations, screen wizards (renewal wizard). | Bulk DML > 200, integration callouts, complex calculations. |
| **Apex Trigger / Handler** | Bulk-safe lifecycle (auto-create lines on subscription create, cascade status). Thin trigger; logic in handler. | Anything that needs an external callout (use queueable / event). |
| **Queueable / Batch** | Outbound sync, monthly renewal generation, subscription line proration. | Synchronous user actions. |
| **Platform Events** | "Subscription changed" fan-out to ERP / analytics. | High-frequency narrow updates that fit better as CDC. |
| **Change Data Capture** | Generic mirror to data lake. | Business workflow with branching. |
| **Invocable Apex** | Reusable computations (proration, taxation) callable from Flow. | Direct DML on bulk records — return DTOs and let the caller persist. |

### Anti-patterns to avoid
- Don't add a Master-Detail from `Subscription__c` to `Account` — sharing recalculation will be a bottleneck.
- Don't compute MRR/ARR via formula fields that traverse N-deep relationships; use scheduled batches.
- Don't store snapshot history on `Subscription_Line__c`; use a separate Big Object or external warehouse.
- Don't perform ERP callouts in trigger context; always offload to Queueable / Platform Event consumer.
