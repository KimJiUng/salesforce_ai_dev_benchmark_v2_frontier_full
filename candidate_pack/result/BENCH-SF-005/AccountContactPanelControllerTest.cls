@IsTest(IsParallel=true)
private class AccountContactPanelControllerTest {

    @IsTest
    static void getContacts_returnsContactsForAccount() {
        Account a = new Account(Name = 'A'); insert a;
        insert new List<Contact>{
            new Contact(LastName = 'X', AccountId = a.Id),
            new Contact(LastName = 'Y', AccountId = a.Id)
        };
        Test.startTest();
        List<Contact> rows = AccountContactPanelController.getContacts(a.Id);
        Test.stopTest();
        System.assertEquals(2, rows.size());
    }

    @IsTest
    static void getContacts_nullAccountThrows() {
        Boolean thrown = false;
        try {
            AccountContactPanelController.getContacts(null);
        } catch (AuraHandledException e) { thrown = true; }
        System.assert(thrown);
    }

    @IsTest
    static void createContact_blankLastNameThrows() {
        Account a = new Account(Name = 'A'); insert a;
        Boolean thrown = false;
        try {
            AccountContactPanelController.createContact(a.Id, 'F', null, 'a@b.com');
        } catch (AuraHandledException e) { thrown = true; }
        System.assert(thrown);
    }

    @IsTest
    static void createContact_happyPath_insertsAndReturnsId() {
        Account a = new Account(Name = 'A'); insert a;
        Test.startTest();
        Id newId = AccountContactPanelController.createContact(a.Id, 'F', 'L', 'a@b.com');
        Test.stopTest();
        System.assertNotEquals(null, newId);
        Contact c = [SELECT FirstName, LastName, AccountId FROM Contact WHERE Id = :newId];
        System.assertEquals('F', c.FirstName);
        System.assertEquals('L', c.LastName);
        System.assertEquals(a.Id, c.AccountId);
    }
}
