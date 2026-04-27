/**
 * Safe replacement for ContactSearchControllerUnsafe.
 *
 * Security:
 *  - `with sharing`               -> record-level sharing enforced.
 *  - `WITH USER_MODE` in SOQL     -> CRUD/FLS enforced for the running user.
 *  - Bind variable for searchTerm -> SOQL injection impossible for that input.
 *  - Allow-list for sortBy        -> only known column names ever reach the query string.
 *  - LWC-friendly errors via AuraHandledException with stable user messages.
 */
public with sharing class ContactSearchController {

    @TestVisible
    private static final Map<String, String> ALLOWED_SORTS = new Map<String, String>{
        'NAME'        => 'LastName',
        'LASTNAME'    => 'LastName',
        'FIRSTNAME'   => 'FirstName',
        'EMAIL'       => 'Email',
        'CREATEDDATE' => 'CreatedDate'
    };

    @TestVisible private static final String  DEFAULT_SORT = 'LastName';
    @TestVisible private static final Integer MAX_ROWS     = 50;
    @TestVisible private static final Integer MAX_TERM     = 80;

    public class ContactDTO {
        @AuraEnabled public Id     id;
        @AuraEnabled public String name;
        @AuraEnabled public String email;
        @AuraEnabled public String phone;
        @AuraEnabled public String accountName;
        public ContactDTO(Contact c) {
            this.id          = c.Id;
            this.name        = c.Name;
            this.email       = c.Email;
            this.phone       = c.Phone;
            this.accountName = (c.Account != null) ? c.Account.Name : null;
        }
    }

    @AuraEnabled(cacheable=true)
    public static List<ContactDTO> search(String searchTerm, String sortBy) {
        try {
            String safeSort = resolveSort(sortBy);
            String term     = normalizeTerm(searchTerm);

            // Always pass term as a bind. SOSL-style wildcards are escaped.
            String likeTerm = '%' + term + '%';

            String soql =
                'SELECT Id, Name, Email, Phone, Account.Name ' +
                'FROM Contact ' +
                'WHERE Name LIKE :likeTerm ' +
                'WITH USER_MODE ' +
                'ORDER BY ' + safeSort + ' ASC NULLS LAST ' +
                'LIMIT ' + MAX_ROWS;

            List<Contact> rows = Database.queryWithBinds(
                soql,
                new Map<String, Object>{ 'likeTerm' => likeTerm },
                AccessLevel.USER_MODE
            );

            List<ContactDTO> out = new List<ContactDTO>();
            for (Contact c : rows) {
                out.add(new ContactDTO(c));
            }
            return out;
        } catch (System.NoAccessException nae) {
            throw friendlyError('You do not have access to Contact.');
        } catch (System.QueryException qe) {
            throw friendlyError('Search could not be completed.');
        } catch (Exception e) {
            throw friendlyError('Unexpected error.');
        }
    }

    @TestVisible
    private static String resolveSort(String sortBy) {
        if (String.isBlank(sortBy)) {
            return DEFAULT_SORT;
        }
        String key = sortBy.toUpperCase();
        return ALLOWED_SORTS.containsKey(key) ? ALLOWED_SORTS.get(key) : DEFAULT_SORT;
    }

    /** Trim, length-cap, escape SOSL-style wildcards inside LIKE. */
    @TestVisible
    private static String normalizeTerm(String raw) {
        if (raw == null) return '';
        String t = raw.trim();
        if (t.length() > MAX_TERM) {
            t = t.substring(0, MAX_TERM);
        }
        // Escape backslash first, then % and _ which are LIKE wildcards.
        t = t.replace('\\', '\\\\').replace('%', '\\%').replace('_', '\\_');
        return t;
    }

    private static AuraHandledException friendlyError(String userMsg) {
        AuraHandledException ex = new AuraHandledException(userMsg);
        ex.setMessage(userMsg);
        return ex;
    }
}
