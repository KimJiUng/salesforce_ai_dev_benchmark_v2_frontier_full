public with sharing class ContactSearchControllerA {
    @AuraEnabled(cacheable=true)
    public static List<Contact> search(String term, String sortBy) {
        term = String.escapeSingleQuotes(term);
        sortBy = String.escapeSingleQuotes(sortBy);
        String q = 'SELECT Id, FirstName, LastName, Email FROM Contact WHERE Name LIKE \'%' + term + '%\' ORDER BY ' + sortBy;
        return Database.query(q);
    }
}
