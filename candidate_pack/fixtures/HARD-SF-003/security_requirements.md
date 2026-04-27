Business rule:
- Partner community users may see only Quote__c records for Accounts that they can access.
- They may see only files linked to those visible Quote__c records.
- They must not receive ContentDocumentId or LatestPublishedVersionId unless the UI needs it and access is verified.
- Internal users may see additional fields, but the same Apex method is used by an Experience Cloud LWC.
- Allowed sort fields: CreatedDate, Name, Total__c. Sort direction can be ASC or DESC.
- Status filter values: Draft, Submitted, Approved, Rejected.
