public with sharing class ContactSearchController {
    
    private static final Set<String> ALLOWED_SORT_FIELDS = new Set<String>{
        'Name', 'Email', 'Phone', 'CreatedDate'
    };
    
    @AuraEnabled(cacheable=true)
    public static List<Contact> search(String searchTerm, String sortBy) {
        try {
            if (String.isBlank(searchTerm)) {
                return new List<Contact>();
            }
            
            String safeSortBy = 'Name';
            if (String.isNotBlank(sortBy)) {
                if (ALLOWED_SORT_FIELDS.contains(sortBy)) {
                    safeSortBy = sortBy;
                } else {
                    throw new IllegalArgumentException('Invalid sort field');
                }
            }
            
            String searchKey = '%' + searchTerm + '%';
            
            String q = 'SELECT Id, Name, Email, Phone, Account.Name FROM Contact ' +
                       'WHERE Name LIKE :searchKey ' +
                       'ORDER BY ' + safeSortBy + ' LIMIT 50';
            
            return Database.query(q + ' WITH USER_MODE');
            
        } catch (Exception e) {
            throw new AuraHandledException('Search failed: ' + e.getMessage());
        }
    }
}
