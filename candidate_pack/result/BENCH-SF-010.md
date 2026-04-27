# BENCH-SF-010 - Deployment Failure RCA

## 1. Root cause groups

| Group | Errors | Primary or cascading | Analysis |
|---|---|---|---|
| Missing metadata dependency | `No such column Billing_Email__c on Account`, layout field missing | Primary | Apex and layout reference `Account.Billing_Email__c`, but the field is absent from the deployment or target org. |
| Object deployment/dependency failure | `Invalid type: Invoice__c`, trigger dependent class invalid | Cascading | Tests and triggers compile after object/class dependencies. If `Invoice__c` fails to deploy, any Apex using it fails. |
| Required field migration risk | `Cannot update a field to be required if existing records do not have a value` | Primary | Existing `Invoice__c` records have null values in a field being made required. |
| Picklist metadata mismatch | `Picklist value: Enterprise not found` | Primary | Record type references a picklist value not present in the target value set. |
| Test callout isolation | `TestMethod do not support Web service callouts` | Primary test issue | Test performs callout without `HttpCalloutMock` or triggers production callout behavior. |
| Test assertion/data issue | `Expected invoice total` | Secondary after test setup | Could be real calculation bug, stale test fixture, or missing required metadata/data. |
| Coverage | Org-wide coverage 72% | Release blocker | Even if metadata compiles, production deployment requires at least 75% org-wide Apex coverage. |

## 2. Fix priority

1. Add or correct package entries for `Account.Billing_Email__c`, `Invoice__c`, all `Invoice__c` fields, layout, trigger, and record type dependencies.
2. Backfill existing `Invoice__c` records before making any field required, or deploy as nullable first and enforce later.
3. Add the `Enterprise` picklist value to the controlling/global value set before deploying the record type.
4. Recompile and fix `InvoiceController` after metadata dependencies are present.
5. Refactor callout tests to use `HttpCalloutMock`; do not allow real callouts in tests.
6. Fix invoice total test data and assertions.
7. Add focused tests for uncovered new/changed classes to raise org coverage above 75%.

## 3. Package/dependency checklist

- Confirm `package.xml` includes `CustomObject:Invoice__c`.
- Confirm every referenced `CustomField`, including `Account.Billing_Email__c` and `Invoice__c.Billing_Email__c`, is included.
- Confirm layout metadata does not reference fields omitted from deployment.
- Confirm record type picklist values exist in the target org before record type deployment.
- Confirm object permissions, tabs, compact layouts, and custom metadata used by tests are included.
- Run a local metadata dependency scan for Apex field references before validation.

## 4. Test coverage recovery plan

- Add deterministic test data factories for Account, Invoice, Invoice Lines, and payment/tax configuration.
- Replace org-data assumptions with inserted test records.
- Add tests for `InvoiceController` happy path, empty invoice, tax/discount/rounding, and error path.
- Add tests for trigger behavior only after core object deployment succeeds.
- Review low-coverage classes by line coverage, not only aggregate coverage; target at least 80% before revalidation to leave margin.

## 5. Callout test fix

```apex
@IsTest
private class InvoiceControllerTest {
    private class InvoiceMock implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setBody('{"status":"ok"}');
            return res;
        }
    }

    @IsTest
    static void sendsInvoiceWithMockedCallout() {
        Test.setMock(HttpCalloutMock.class, new InvoiceMock());
        Test.startTest();
        InvoiceController.sendInvoice(/* test invoice id */);
        Test.stopTest();
    }
}
```

## 6. Redeployment checklist

- Deploy missing fields/value sets/object metadata to Full Copy first.
- Run anonymous backfill for fields that will become required and verify zero nulls.
- Validate Apex compile after metadata deployment.
- Run `RunLocalTests` and verify no real callouts occur.
- Verify coverage is at least 75%, preferably 80%+.
- Confirm deployment user has access to all metadata types.
- Re-run validation with the same package that will be promoted to production.
