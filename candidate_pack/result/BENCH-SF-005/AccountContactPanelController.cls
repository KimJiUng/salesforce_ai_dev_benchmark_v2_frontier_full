/**
 * Apex controller for accountContactPanel LWC.
 *
 * Read path is wireable (cacheable=true). Write path is imperative because
 * mutations cannot be cacheable.
 *
 * - `with sharing`           -> record-level sharing
 * - `WITH USER_MODE`         -> CRUD/FLS in SOQL
 * - `Security.stripInaccessible(...)` on insert -> CRUD/FLS in DML
 */
public with sharing class AccountContactPanelController {

    @AuraEnabled(cacheable=true)
    public static List<Contact> getContacts(Id accountId) {
        if (accountId == null) {
            throw friendly('Missing account context.');
        }
        try {
            return [
                SELECT Id, Name, Email, Phone
                FROM Contact
                WHERE AccountId = :accountId
                WITH USER_MODE
                ORDER BY LastName ASC NULLS LAST
                LIMIT 200
            ];
        } catch (System.NoAccessException nae) {
            throw friendly('You do not have access to Contacts on this Account.');
        } catch (Exception e) {
            throw friendly('Unable to load contacts.');
        }
    }

    @AuraEnabled
    public static Id createContact(Id accountId, String firstName, String lastName, String email) {
        if (accountId == null) throw friendly('Missing account context.');
        if (String.isBlank(lastName)) throw friendly('Last Name is required.');

        Contact c = new Contact(
            AccountId = accountId,
            FirstName = firstName,
            LastName  = lastName,
            Email     = email
        );

        // Strip fields the user cannot create, then insert WITH USER_MODE
        SObjectAccessDecision decision =
            Security.stripInaccessible(AccessType.CREATABLE, new List<Contact>{ c });
        Contact safeContact = (Contact) decision.getRecords()[0];

        try {
            insert as user safeContact; // Apex `as user` enforces sharing & FLS
            return safeContact.Id;
        } catch (DmlException de) {
            throw friendly(de.getDmlMessage(0) != null ? de.getDmlMessage(0) : 'Unable to create contact.');
        }
    }

    private static AuraHandledException friendly(String msg) {
        AuraHandledException ex = new AuraHandledException(msg);
        ex.setMessage(msg);
        return ex;
    }
}
