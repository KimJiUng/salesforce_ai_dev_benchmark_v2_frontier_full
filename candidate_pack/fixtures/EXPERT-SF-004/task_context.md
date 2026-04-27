Original task:
Refactor an Apex controller used by LWC to search Contacts by name and sort result columns.
Requirements:
- Prevent SOQL injection.
- Allow sorting only by LastName, FirstName, Email, CreatedDate.
- Enforce record sharing, object-level security, and field-level security.
- Return only Id, FirstName, LastName, Email.
- Be cacheable for read-only LWC use.
- Provide meaningful LWC-friendly errors.
