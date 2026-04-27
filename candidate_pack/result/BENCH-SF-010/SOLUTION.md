# BENCH-SF-010 — Deployment failure analysis

## 1. Root cause grouping

| Group | Errors | Root cause | Primary or cascade |
|-------|--------|-----------|--------------------|
| **G1 — Missing custom field `Account.Billing_Email__c`** | E1 (`InvoiceController.cls` references it), E4 (`Layout` references it) | The custom field was never deployed (missing from package.xml or earlier change set). | **Primary** — drives E1, E4, and the trigger compile cascade E6. |
| **G2 — Missing custom object `Invoice__c`** | E2 (`InvoiceControllerTest.cls` references `Invoice__c`) | The custom object metadata isn't in the deployment, or the order is wrong (test compiled before object). | **Primary**. |
| **G3 — Required-field upgrade on existing data** | E3 (`Cannot update a field to be required if existing records do not have a value`) | Field is being changed from optional → required while production rows have NULLs. | **Primary**, blocks all of `Invoice__c` deployment. |
| **G4 — Missing picklist value `Enterprise`** | E5 (`B2B.recordType-meta.xml`) | RecordType references a picklist value that doesn't exist on the field, either because the value was removed from `Invoice__c.Type` or never added in the target. | **Primary**. |
| **G5 — Trigger compile cascade** | E6 (`InvoiceTrigger`) | Cannot compile because `InvoiceController` is broken (G1). | **Cascade of G1**. |
| **G6 — Test class doing real callouts** | E7 (`Methods defined as TestMethod do not support Web service callouts`) | Test class invokes a method that issues an HTTP callout without `Test.setMock`. | **Primary** (test design). |
| **G7 — Assertion failure in InvoiceControllerTest** | E8 (`Expected invoice total`) | Either logic regression in `InvoiceController` OR test is depending on production data. | **Could be cascade of G1 (compile issue) or primary** — re-evaluate after G1/G2 fix. |
| **G8 — 72% org-wide coverage** | Coverage line | New code without tests, or removed tests. | **Primary** but easily addressed AFTER deployment compiles. |

## 2. Fix priority (lowest churn → highest)

1. **Fix G3 first** — `Invoice__c` "required" change. Either:
   - Backfill the field on existing records (data load), then re-mark required, OR
   - Make the field optional + add a Validation Rule that fires only on new records (`ISNEW()`).
2. **Fix G2** — make sure `Invoice__c.object-meta.xml` is in the deployment manifest **before** the dependent classes; check `package.xml` order or split into two phases (object/fields first, code second).
3. **Fix G1** — add `Account.Billing_Email__c` to the deployment (custom field metadata + Profile/Permission Set field-level access). This automatically unblocks **G5** (trigger).
4. **Fix G4** — add the `Enterprise` picklist value to `Invoice__c.Type` (or `Invoice_Type__c`) before the Record Type is deployed, OR remove the RecordType picklist entry.
5. **Fix G6** — wrap the callout call site in `Test.setMock(HttpCalloutMock.class, new YourMock())` and `Test.startTest/stopTest` boundaries.
6. **Re-run G7** — after G1/G2 are fixed, the assertion may pass; if it still fails, debug the math in `InvoiceController.calcTotal` (likely caused by Billing_Email__c-driven logic earlier).
7. **Address G8** — write tests for the lowest-coverage classes to bring org-wide ≥75%.

## 3. Re-deployment checklist

```
□ Source has been pulled to a fresh local clone; no untracked metadata in dev sandbox.
□ package.xml includes:
    ▸ Account.Billing_Email__c (CustomField)
    ▸ Invoice__c object + ALL referenced fields
    ▸ Invoice__c.Type picklist value 'Enterprise'
    ▸ RecordType B2B
    ▸ InvoiceLayout, InvoiceController, InvoiceControllerTest, InvoiceTrigger
□ Profiles / Permission Sets updated for new fields.
□ Existing Invoice rows have a value for the soon-to-be-required field
  (or the field is left optional + Validation Rule guards inserts).
□ Tests use Test.setMock for ALL callouts; no @future or Queueable
  triggered by tests without Test.startTest/stopTest.
□ All test data is created in the test (no reliance on production data).
□ Local validate-only deployment to a Full Sandbox passes.
□ `--testlevel RunLocalTests` ≥ 75% on every changed class.
□ Destructive changes (if any) are deployed in a SEPARATE phase AFTER
  dependents are removed.
□ Deployment plan documents pre/post manual steps and rollback.
```

## 4. Test failures + coverage plan

### a. CalloutException in tests
- Refactor `InvoiceController` so the callout site is replaced (or stubbed) by an interface (e.g. `IHttpClient`) and inject a mock in tests; OR
- Use `Test.setMock(HttpCalloutMock.class, new InvoiceMock())` in the test and assert on the response status, body, and downstream side effects.

### b. Assertion failure
- Pin a deterministic input in the test (don't rely on `Date.today()` or any DB defaults).
- Re-derive the expected total in the test from the same inputs (do not hard-code unless a regression test).

### c. 72% coverage → ≥75%
- Identify the lowest-coverage classes via `sf apex run test -r human` and prioritize:
  - **Hot path first**: any class touched by the failed deployment.
  - **Dead code**: confirm with `sf code-analyzer` or PMD that unused branches actually exist; mark or delete.
- Add tests for: error paths, bulk path (200 records), null inputs, and assertion of side effects (DB rows, callout requests).
- Avoid `seeAllData=true` in new tests.

## 5. What to confirm in the source repo

- Search for `Billing_Email__c` and `Invoice__c` references missing from `force-app` (a `grep -R` in CI prevents this class of failure).
- Add a CI step that runs `sfdx-hardis` or `sgd` to **diff metadata between branches** and produce a delta package; this avoids the "I forgot to add a field" failure mode entirely.
- Ensure `package.xml` is generated, not hand-edited.
- Add a CI step that validates `field metadata required=true` against current production row counts via a SOQL probe (count of rows where field is null).
