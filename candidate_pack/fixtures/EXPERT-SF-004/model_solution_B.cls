public inherited sharing class ContactSearchControllerB {
    private static final Set<String> ALLOWED_SORTS = new Set<String>{'LastName','FirstName','Email','CreatedDate'};

    @AuraEnabled(cacheable=true)
    public static List<Contact> search(String term, String sortBy) {
        if (!Schema.sObjectType.Account.isAccessible()) {
            throw new AuraHandledException('No access');
        }
        String fieldName = ALLOWED_SORTS.contains(sortBy) ? sortBy : 'LastName';
        String likeTerm = '%' + term + '%';
        return Database.query('SELECT Id, FirstName, LastName, Email FROM Contact WHERE Name LIKE :likeTerm ORDER BY ' + fieldName + ' LIMIT 50');
    }
}
