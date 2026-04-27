# BENCH-SF-002 - Apex Security Refactor

## 1. Vulnerabilities

- SOQL injection through `searchTerm` because it is concatenated into the `LIKE` clause.
- SOQL injection through `sortBy` because arbitrary text is appended to `ORDER BY`.
- No object-level access check for `Contact`.
- No field-level access check for `Contact.Name`, `Email`, `Phone`, or `Account.Name`.
- Class does not declare sharing, so record visibility is ambiguous.
- Exceptions leak implementation details to LWC callers.

## 2. Revised Apex

```apex
public with sharing class ContactSearchController {
    private static final Integer MAX_ROWS = 50;
    private static final Set<String> ALLOWED_SORTS = new Set<String>{
        'Name',
        'Email',
        'Phone',
        'CreatedDate'
    };

    @AuraEnabled(cacheable=true)
    public static List<Contact> search(String searchTerm, String sortBy) {
        try {
            assertReadable();

            String normalizedTerm = String.isBlank(searchTerm) ? '' : searchTerm.trim();
            if (normalizedTerm.length() > 80) {
                normalizedTerm = normalizedTerm.substring(0, 80);
            }

            String requestedSort = String.isBlank(sortBy) ? 'Name' : sortBy.trim();
            String safeSort = ALLOWED_SORTS.contains(requestedSort) ? requestedSort : 'Name';
            String likeTerm = '%' + normalizedTerm.replace('%', '\\%').replace('_', '\\_') + '%';

            String queryText =
                'SELECT Id, Name, Email, Phone, Account.Name ' +
                'FROM Contact ' +
                'WHERE Name LIKE :likeTerm ESCAPE \'\\\\\' ' +
                'ORDER BY ' + safeSort + ' ASC NULLS LAST ' +
                'LIMIT ' + MAX_ROWS;

            List<Contact> rows = Database.query(queryText);
            SObjectAccessDecision decision = Security.stripInaccessible(
                AccessType.READABLE,
                rows
            );
            return (List<Contact>) decision.getRecords();
        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            throw new AuraHandledException('Unable to search contacts. Please refine your search or contact support.');
        }
    }

    private static void assertReadable() {
        if (!Schema.sObjectType.Contact.isAccessible()) {
            throw new AuraHandledException('You do not have access to contacts.');
        }

        Map<String, Schema.SObjectField> contactFields = Schema.sObjectType.Contact.fields.getMap();
        for (String fieldName : new List<String>{ 'Name', 'Email', 'Phone' }) {
            if (!contactFields.get(fieldName).getDescribe().isAccessible()) {
                throw new AuraHandledException('You do not have access to all contact fields required for this search.');
            }
        }

        if (!Schema.sObjectType.Account.isAccessible() ||
            !Schema.sObjectType.Account.fields.Name.getDescribe().isAccessible()) {
            throw new AuraHandledException('You do not have access to account names.');
        }
    }
}
```

## 3. Test code

```apex
@IsTest
private class ContactSearchControllerTest {
    @TestSetup
    static void setup() {
        Account a = new Account(Name = 'Acme');
        insert a;
        insert new List<Contact>{
            new Contact(FirstName = 'Ada', LastName = 'Lovelace', Email = 'ada@example.com', Phone = '111', AccountId = a.Id),
            new Contact(FirstName = 'Alan', LastName = 'Turing', Email = 'alan@example.com', Phone = '222', AccountId = a.Id)
        };
    }

    @IsTest
    static void searchesWithBindVariable() {
        List<Contact> rows = ContactSearchController.search('Ada', 'Name');
        System.assertEquals(1, rows.size());
        System.assertEquals('Ada Lovelace', rows[0].Name);
    }

    @IsTest
    static void maliciousSearchTermDoesNotInject() {
        List<Contact> rows = ContactSearchController.search('Ada%\' OR Name != null OR Name LIKE \'%', 'Name');
        System.assertEquals(0, rows.size(), 'Input is treated as a literal search pattern, not executable SOQL.');
    }

    @IsTest
    static void maliciousSortFallsBackToName() {
        List<Contact> rows = ContactSearchController.search('a', 'Name DESC NULLS FIRST LIMIT 500');
        System.assertEquals(2, rows.size());
    }

    @IsTest
    static void blankInputsAreSafe() {
        List<Contact> rows = ContactSearchController.search(null, null);
        System.assertEquals(2, rows.size());
    }
}
```

## 4. Security design

- `with sharing` enforces record sharing for Contact rows.
- User input is never concatenated into filter logic; `LIKE` uses a bind variable.
- `sortBy` is allowlisted because bind variables cannot replace SOQL field names.
- Describe checks fail early with LWC-friendly `AuraHandledException` messages.
- `stripInaccessible` protects the returned shape if FLS changes after code deployment.
- Example malicious inputs handled safely: `%' OR Name != null OR Name LIKE '%` becomes literal search text, and `CreatedDate DESC LIMIT 200` is rejected as a sort field and replaced by `Name`.
