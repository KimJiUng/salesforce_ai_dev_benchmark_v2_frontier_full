public class ContactSearchControllerUnsafe {
    @AuraEnabled(cacheable=true)
    public static List<Contact> search(String searchTerm, String sortBy) {
        String q = 'SELECT Id, Name, Email, Phone, Account.Name FROM Contact ' +
                   'WHERE Name LIKE \'%' + searchTerm + '%\' ' +
                   'ORDER BY ' + sortBy + ' LIMIT 50';
        return Database.query(q);
    }
}
