# BENCH-SF-011 - Subscription Billing Data Model

## 1. Object, field, and relationship design

| Object | Key fields | Relationships |
|---|---|---|
| `Subscription__c` | `Name`, `Account__c`, `Status__c`, `Start_Date__c`, `End_Date__c`, `Renewal_Date__c`, `External_Billing_Id__c`, `ARR__c`, `CurrencyIsoCode` | Master-detail or lookup to Account. Lookup to Contract if contracts govern terms. |
| `Subscription_Line__c` | `Subscription__c`, `Product__c`, `Quantity__c`, `Unit_Price__c`, `Start_Date__c`, `End_Date__c`, `Status__c`, `External_Billing_Line_Id__c`, `Line_Hash__c`, `CurrencyIsoCode` | Detail to Subscription, lookup to Product2. |
| `Billing_Sync_Message__c` | `Source_Record_Id__c`, `Message_Type__c`, `External_Id__c`, `Payload_Hash__c`, `Status__c`, `Attempt_Count__c`, `Last_Error__c`, `Next_Attempt_At__c` | Lookup to Subscription/Line when possible. |
| `Billing_Snapshot__c` or Big Object | `Account__c`, `Subscription__c`, `Period__c`, `Amount__c`, `External_Billing_Id__c` | Used for historical invoice/subscription line history if Salesforce needs searchable summaries. |

Recommended relationship: Account 1-* Subscription 1-* Subscription Line. Keep 30M invoices and deep history in ERP or a Big Object/external object unless Salesforce users need operational interaction.

## 2. Sharing and security

- `Subscription__c` should be private by default and shared through Account ownership/territory rules.
- Sales users receive access through Account access; restrict to their Account subscriptions.
- Billing Ops receives View All/Modify All on billing objects through permission sets.
- External partner users should not access billing objects unless explicitly required; if required, use Experience Cloud sharing sets or account relationship sharing.
- Use restriction rules/scoping rules for region or data residency constraints.
- Field-level security hides unit price, billing identifiers, and integration status from non-Billing profiles as needed.

## 3. External ID and integration design

- `Subscription__c.External_Billing_Id__c`: External ID, Unique, case-sensitive if ERP IDs are case-sensitive.
- `Subscription_Line__c.External_Billing_Line_Id__c`: External ID, Unique.
- `Billing_Sync_Message__c.External_Id__c`: idempotency key for inbound/outbound messages.
- `Line_Hash__c` stores a deterministic hash of Product, Quantity, Price, Start/End Date, and Status to avoid unnecessary updates.
- Use platform events or outbox records for async sync; do not call ERP directly from triggers.
- Preserve ERP as system of record for invoices, payments, and tax.

## 4. Monthly renewal SOQL

```soql
SELECT Id, Account__c, Renewal_Date__c, Status__c,
       (SELECT Id, Product__c, Quantity__c, Unit_Price__c, Start_Date__c, End_Date__c, Status__c
        FROM Subscription_Lines__r
        WHERE Status__c = 'Active'
        LIMIT 500)
FROM Subscription__c
WHERE Status__c = 'Active'
AND Renewal_Date__c >= :monthStart
AND Renewal_Date__c < :nextMonthStart
ORDER BY Renewal_Date__c, Id
LIMIT 2000
```

For LDV jobs, process via Batch Apex with a selective filter on indexed `Renewal_Date__c`, `Status__c`, and optionally `Region__c`.

## 5. LDV, indexing, and reporting

- Request custom indexes for `Subscription__c(Status__c, Renewal_Date__c)` if query plans show poor selectivity.
- Avoid rollup summary fields over millions of lines if write volume is high; use async rollups or summary objects.
- Partition operational queries by date, status, account, and region.
- Use skinny tables only after confirming a stable query pattern with Salesforce Support.
- Do not replicate all 30M invoice rows as standard objects unless users need record-level workflows; use external objects, Big Objects, or analytics.

## 6. Apex, Flow, and integration boundaries

- Apex owns bulk sync, idempotency, complex pricing, and reconciliation jobs.
- Flow owns simple user workflows such as approval or status transitions, not LDV aggregation.
- ERP owns invoice/payment/tax calculation and final invoice state.
- Salesforce owns sales/service engagement, subscription visibility, renewal workflow, and exception handling.
- Integration layer owns retry, dead-letter queue, observability, and replay.
