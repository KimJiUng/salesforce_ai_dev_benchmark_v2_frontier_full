# HARD-SF-005 - Complex Deployment Failure RCA and Fix Plan

## 1. Failure classification

| Failure | Classification | Root cause |
|---|---|---|
| `MIXED_DML_OPERATION` in `UserProvisioningTest` | Test isolation / setup object sequencing | Test inserts non-setup objects and `PermissionSetAssignment` in one transaction without `System.runAs` or async separation. |
| Lead validation: `Partner leads require Partner_Region__c` | Target org validation/data difference | Developer sandbox had inactive validation rule; target requires field. |
| Duplicate `External_Id__c` | Test data isolation | Tests reuse hard-coded `TEST-001`; target/full copy already has or parallel tests create duplicates. |
| Missing ContentVersion template | Test data dependency | Test relies on org data file `Approved Quote Template`. |
| Account rollup expected 1000 actual 0 | Async timing | Test does not call `Test.stopTest()` to flush async rollup. |
| Overall coverage 74% | Coverage blocker | New/changed classes under-tested; `QuotePdfController` and `RenewalOrchestrator` are low. |
| Missing `APAC-Partner` picklist | Metadata dependency | Target org lacks picklist value referenced by tests/config. |
| Protected visibility differs for custom metadata | Metadata/environment drift | Source and target custom metadata packaging/visibility mismatch. |

## 2. Fix priority

1. Fix metadata drift first: deploy/add `Lead.Partner_Region__c` value `APAC-Partner` and align `Billing_Config__mdt.Default` visibility.
2. Patch deterministic test data failures: Partner Region, unique external IDs, template creation.
3. Patch Mixed DML test by separating setup DML with `System.runAs` or async.
4. Patch async rollup test with `Test.startTest()`/`Test.stopTest()`.
5. Add focused tests to lift `RenewalOrchestrator` and `QuotePdfController` above 75%.
6. Re-run validation. Avoid chasing cascade failures before metadata and test isolation are fixed.

## 3. Test patch examples

### Mixed DML

```apex
@IsTest
static void createPortalUser_shouldAssignPermissionSet() {
    Account a = new Account(Name = 'Portal Account');
    insert a;
    Contact c = new Contact(LastName = 'Portal', AccountId = a.Id, Email = 'portal@example.com');
    insert c;

    User adminUser = [SELECT Id FROM User WHERE Id = :UserInfo.getUserId()];
    System.runAs(adminUser) {
        User u = TestUserFactory.portalUser(c.Id);
        insert u;

        PermissionSet ps = [SELECT Id FROM PermissionSet WHERE Name = 'Partner_User' LIMIT 1];
        insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = ps.Id);
    }
}
```

### Lead validation

```apex
Lead l = new Lead(
    LastName = 'Partner',
    Company = 'Partner Co',
    LeadSource = 'Partner',
    Partner_Region__c = 'APAC-Partner'
);
insert l;
```

### Unique external IDs

```apex
String externalId = 'TEST-' + Test.getRunId() + '-' + methodName;
```

### Template file

```apex
ContentVersion template = new ContentVersion(
    Title = 'Approved Quote Template',
    PathOnClient = 'ApprovedQuoteTemplate.pdf',
    VersionData = Blob.valueOf('test template')
);
insert template;
```

### Async rollup

```apex
Test.startTest();
update accountOrChildRecordsThatTriggerRollup;
Test.stopTest();

Account refreshed = [SELECT Rollup__c FROM Account WHERE Id = :accountId];
System.assertEquals(1000, refreshed.Rollup__c);
```

## 4. Metadata and pipeline improvements

- Add a pre-validation metadata diff for picklist values, global value sets, custom metadata records, and protected visibility.
- Fail PR validation if tests query org data such as `ContentVersion` templates without creating records.
- Add static scan for hard-coded External IDs in test classes.
- Require target org validation rules to be represented in scratch/dev environments.
- Split deployment into dependency layers: metadata prerequisites, Apex/classes, tests/config, activation steps.
- Keep a backout package for metadata activations that can safely be rolled back.

## 5. Revalidation checklist

- `APAC-Partner` exists in target Lead picklist and record type assignments.
- `Billing_Config__mdt.Default` visibility matches package/deployment model.
- All tests create their own data.
- No test depends on existing `ContentVersion`.
- All async tests use `Test.stopTest()`.
- Coverage exceeds 75%; target 80%+ before production validation.
- Run validation in Full Copy with `RunLocalTests` using the exact production package.
