Assumed metadata:
- Account.Open_Pipeline__c: Currency(18,2)
- Account.Strategic__c: Checkbox
- Opportunity.Amount: Currency
- Opportunity.IsClosed: standard boolean
- Opportunity.AccountId: standard lookup
- Opportunity.LastModifiedDate is indexed by Salesforce as a standard audit field, but not enough alone for every query shape.
- A custom object Rollup_Recalculation_Request__c can be introduced if justified.
