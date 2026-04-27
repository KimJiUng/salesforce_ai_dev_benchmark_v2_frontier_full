@IsTest(IsParallel=true)
private class ContactSearchControllerTest {

    @TestSetup
    static void setup() {
        Account a = new Account(Name = 'Acme');
        insert a;
        insert new List<Contact>{
            new Contact(FirstName = 'Alice', LastName = 'Anderson', Email = 'a@x.com', AccountId = a.Id),
            new Contact(FirstName = 'Bob',   LastName = 'Brown',    Email = 'b@x.com', AccountId = a.Id),
            new Contact(FirstName = 'Eve',   LastName = 'Evans',    Email = 'e@x.com', AccountId = a.Id)
        };
    }

    @IsTest
    static void search_returnsRowsForMatchingTerm() {
        List<ContactSearchController.ContactDTO> rows =
            ContactSearchController.search('Anders', 'LastName');
        System.assertEquals(1, rows.size(), 'one match for Anders');
        System.assertEquals('a@x.com', rows[0].email);
    }

    @IsTest
    static void search_blankTerm_matchesAll_butCappedToLimit() {
        List<ContactSearchController.ContactDTO> rows =
            ContactSearchController.search('', null);
        System.assertEquals(3, rows.size());
    }

    @IsTest
    static void unknownSort_fallsBackToDefault() {
        // Malicious "sort" attempt that looks like SQL injection
        String hostile = 'LastName); DROP TABLE Contact; --';
        // Should NOT throw, should NOT use the input verbatim.
        Test.startTest();
        List<ContactSearchController.ContactDTO> rows =
            ContactSearchController.search('Brown', hostile);
        Test.stopTest();
        System.assertEquals(1, rows.size());
    }

    @IsTest
    static void wildcardInTerm_isEscaped_andDoesNotMatchEverything() {
        // '%' user input would historically widen the LIKE; ensure it is escaped.
        List<ContactSearchController.ContactDTO> rows =
            ContactSearchController.search('%', 'LastName');
        System.assertEquals(0, rows.size(),
            'literal % should be escaped, not interpreted as wildcard');
    }

    @IsTest
    static void quoteInTerm_isSafe_viaBindVariable() {
        // Classic injection probe -- bind variable means it can never close the literal.
        List<ContactSearchController.ContactDTO> rows =
            ContactSearchController.search('a\' OR Name LIKE \'%', 'LastName');
        System.assertEquals(0, rows.size());
    }
}
