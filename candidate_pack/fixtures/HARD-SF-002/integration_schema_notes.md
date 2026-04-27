Assumed metadata available or allowed:
- Opportunity.ERP_Sync_Status__c: Picklist(Pending, In Progress, Sent, Failed)
- Opportunity.ERP_External_Id__c: Text(80), External ID, Unique
- Opportunity.ERP_Last_Request_Hash__c: Text(64)
- Integration_Message__c custom object may be introduced with fields:
  - Source_Record_Id__c, Message_Type__c, Idempotency_Key__c, Payload_Hash__c, Status__c,
  - Attempt_Count__c, Next_Attempt_At__c, Last_Error__c, External_Id__c
- Named Credential `ERP` is configured.
