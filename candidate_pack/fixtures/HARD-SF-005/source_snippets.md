Relevant snippets:

UserProvisioningTest:
- Inserts Account, Contact, User, PermissionSetAssignment in one test method.
- Does not use System.runAs.

LeadRoutingTest:
- Creates Lead without Partner_Region__c because validation rule was inactive in the developer sandbox.

OpportunityRenewalBatchTest:
- Uses External_Id__c = 'TEST-001' in every test method.

QuotePdfControllerTest:
- Expects a ContentVersion template already in the org.

AccountTriggerTest:
- Tests async rollup but does not call Test.stopTest().
