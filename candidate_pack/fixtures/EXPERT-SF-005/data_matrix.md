Data needs:
- Account: Name, Service_Tier__c, BillingCountry
- Asset: SerialNumber, Status, InstallDate, AccountId
- WorkOrder: Status, Priority, AccountId, AssetId, EntitlementId
- Entitlement: Status, EndDate, Remaining_Hours__c
- Case: CaseNumber, Status, Subject, LastModifiedDate

Security:
- Field techs must not see billing-only fields.
- Some fields are hidden by field-level security in specific regions.
- Partner subcontractors see fewer Case fields than employees.
