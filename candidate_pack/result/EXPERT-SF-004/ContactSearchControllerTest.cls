@isTest
private class ContactSearchControllerTest {
    
    @testSetup
    static void setup() {
        List<Contact> contacts = new List<Contact>();
        contacts.add(new Contact(FirstName='Alice', LastName='Smith', Email='alice@test.com'));
        contacts.add(new Contact(FirstName='Bob', LastName='Smith', Email='bob@test.com'));
        insert contacts;
    }
    
    @isTest
    static void testValidSearch() {
        Test.startTest();
        List<Contact> results = ContactSearchController.search('Smith', 'FirstName');
        Test.stopTest();
        
        System.assertEquals(2, results.size());
        System.assertEquals('Alice', results[0].FirstName, 'Should sort by FirstName ASC');
    }
    
    @isTest
    static void testBlankTerm() {
        Test.startTest();
        List<Contact> results = ContactSearchController.search('', 'LastName');
        Test.stopTest();
        
        System.assertEquals(0, results.size(), 'Should return empty list for blank term');
    }
    
    @isTest
    static void testInvalidSortField() {
        Test.startTest();
        try {
            ContactSearchController.search('Smith', 'Phone'); // Not in allowlist
            System.assert(false, 'Exception should be thrown');
        } catch (AuraHandledException e) {
            System.assert(e.getMessage().contains('Invalid sort field'));
        }
        Test.stopTest();
    }
}
