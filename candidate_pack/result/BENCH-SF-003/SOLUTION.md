# BENCH-SF-003 — OpportunityDiscountService Test

## 1. Test class
See `OpportunityDiscountServiceTest.cls`.

## 2. Method-by-method coverage
| Test | Behavior verified |
|------|-------------------|
| `appliesPercent_toPositiveAmount` | Happy path: Amount × percent stored on `Discount__c`. |
| `boundary_zeroPercent_setsZero` | Lower boundary (0) is accepted and produces 0. |
| `boundary_50Percent_isAccepted` | Upper inclusive boundary (0.50). |
| `invalidPercent_above50_throws` | >0.50 must throw `AuraHandledException`. |
| `invalidPercent_negative_throws` | <0 must throw. |
| `invalidPercent_null_throws` | null must throw. |
| `emptyAndNullInputIds_areNoOps` | No SOQL/DML when input is null/empty. |
| `amountNull_setsDiscountZero` | Null Amount path keeps Discount = 0 instead of NPE. |
| `bulk_200_processedInSingleSoqlAndDml` | Verifies the service is bulk-safe via `Limits.getQueries()` / `getDmlStatements()`. |

## 3. `@testSetup` decision
Not used. Each test needs different fixture shapes (different Amounts, including `null`; bulk vs single). A shared @testSetup would force every test to query/copy the records and would couple them. With `IsParallel=true`, per-test data is also a better fit.

## 4. Production-code suggestions (≤3 lines)
1. Validate that callers don't pass `>10,000` IDs by chunking inside the service (current SOQL `IN` cap is 100k binds, but selective indexes degrade beyond ~2k IDs).
2. Use `Database.update(opps, false)` so a single failing record (validation rule, locked row) does not roll back the whole batch — surface SaveResult errors to the caller.
3. Enforce CRUD/FLS via `WITH USER_MODE` on the SELECT and `Schema.SObjectField.isUpdateable()` (or `Security.stripInaccessible`) on the UPDATE so the LWC respects the user's permissions.
