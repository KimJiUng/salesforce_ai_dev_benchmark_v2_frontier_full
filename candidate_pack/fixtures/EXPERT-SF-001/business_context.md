Company: B2B SaaS moving from spreadsheets + ERP-only billing to Salesforce-centered quote-to-cash.
Users:
- 800 sales/service users across 5 regions
- 3,500 partner community users
- 80 finance users in ERP only

Core objects/processes:
- Account, Contact, Opportunity, Quote, Contract, Subscription, Asset, Entitlement, Case
- ERP remains system of record for invoices/payments/tax.
- Salesforce should be system of engagement and operational workflow.

Constraints:
- 30M historical invoices, 12M subscription line history, 90M usage events/year.
- Data residency differs for EU/APAC.
- Partners can only see their accounts, quotes, assets, and cases.
- Finance requires idempotent integrations and auditability.
- Phase 1 must launch in 6 months.
