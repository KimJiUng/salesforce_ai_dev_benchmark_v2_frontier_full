# EXPERT-SF-004 - AI-Generated Apex Code Review and Final Patch

## 1. Solution A critique

Strengths:

- Declares `with sharing`.
- Uses `String.escapeSingleQuotes` for `term`.
- Query returns the requested Contact fields.

Defects:

- Escaping `sortBy` does not prevent ORDER BY injection because field names and clauses are still executable SOQL text.
- No sort allowlist.
- No object-level or field-level security checks.
- No null/blank handling.
- No limit.
- No LWC-friendly error handling.
- Uses `Name LIKE` while only returning First/Last/Email; requirements say search Contacts by name, so this is acceptable, but must be bounded and safe.

## 2. Solution B critique

Strengths:

- Uses a sort allowlist.
- Uses a bind variable for `LIKE`.
- Adds `LIMIT 50`.
- Uses `inherited sharing`, which is acceptable for LWC if callers run in the intended sharing context.

Defects:

- Checks `Account.isAccessible()` instead of `Contact.isAccessible()`.
- Does not check Contact field-level security.
- Does not handle null `term`; `'%'+term+'%'` can become unsafe/incorrect.
- No LWC-friendly error detail.
- Does not use `stripInaccessible` or user-mode query.
- Better direction than A, but not production-ready as-is.

## 3. Final recommendation

Use B's allowlist and bind-variable direction, but replace the incorrect Account access check and add CRUD/FLS, blank input handling, bounded result size, and consistent `AuraHandledException` errors.

## 4. Revised Apex code

```apex
public inherited sharing class ContactSearchController {
    private static final Integer MAX_ROWS = 50;
    private static final Set<String> ALLOWED_SORTS = new Set<String>{
        'LastName',
        'FirstName',
        'Email',
        'CreatedDate'
    };

    @AuraEnabled(cacheable=true)
    public static List<Contact> search(String term, String sortBy) {
        try {
            assertContactReadAccess();

            String normalizedTerm = String.isBlank(term) ? '' : term.trim();
            if (normalizedTerm.length() > 80) {
                normalizedTerm = normalizedTerm.substring(0, 80);
            }

            String fieldName = ALLOWED_SORTS.contains(sortBy) ? sortBy : 'LastName';
            String likeTerm = '%' + normalizedTerm.replace('%', '\\%').replace('_', '\\_') + '%';

            String queryText =
                'SELECT Id, FirstName, LastName, Email ' +
                'FROM Contact ' +
                'WHERE Name LIKE :likeTerm ESCAPE \'\\\\\' ' +
                'ORDER BY ' + fieldName + ' ASC NULLS LAST ' +
                'LIMIT ' + MAX_ROWS;

            List<Contact> rows = Database.query(queryText);
            return (List<Contact>) Security.stripInaccessible(
                AccessType.READABLE,
                rows
            ).getRecords();
        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            throw new AuraHandledException('Unable to search contacts.');
        }
    }

    private static void assertContactReadAccess() {
        if (!Schema.sObjectType.Contact.isAccessible()) {
            throw new AuraHandledException('You do not have access to contacts.');
        }

        for (Schema.SObjectField fieldToken : new List<Schema.SObjectField>{
            Contact.FirstName,
            Contact.LastName,
            Contact.Email
        }) {
            if (!fieldToken.getDescribe().isAccessible()) {
                throw new AuraHandledException('You do not have access to all required contact fields.');
            }
        }
    }
}
```

## 5. Test code / outline

```apex
@IsTest
private class ContactSearchControllerTest {
    @TestSetup
    static void setupData() {
        insert new List<Contact>{
            new Contact(FirstName = 'Ada', LastName = 'Lovelace', Email = 'ada@example.com'),
            new Contact(FirstName = 'Grace', LastName = 'Hopper', Email = 'grace@example.com')
        };
    }

    @IsTest
    static void searchesByName() {
        List<Contact> rows = ContactSearchController.search('Ada', 'LastName');
        System.assertEquals(1, rows.size());
        System.assertEquals('Ada', rows[0].FirstName);
    }

    @IsTest
    static void sortInjectionFallsBack() {
        List<Contact> rows = ContactSearchController.search('a', 'LastName DESC LIMIT 500');
        System.assertEquals(2, rows.size());
    }

    @IsTest
    static void termInjectionIsLiteral() {
        List<Contact> rows = ContactSearchController.search('%\' OR Email != null OR Name LIKE \'%', 'Email');
        System.assertEquals(0, rows.size());
    }

    @IsTest
    static void blankInputsAreAllowed() {
        List<Contact> rows = ContactSearchController.search(null, null);
        System.assertEquals(2, rows.size());
    }
}
```

## 6. Easy-to-miss review pitfalls

- Escaping a sort field is not the same as allowlisting it.
- Checking the wrong object (`Account`) can look security-conscious while providing no Contact protection.
- `cacheable=true` means the method must remain read-only.
- FLS must match every returned field, not only filter fields.
- LWC-friendly errors should not leak SOQL strings or exception internals.
