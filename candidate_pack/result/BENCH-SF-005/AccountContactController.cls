public with sharing class AccountContactController {
    @AuraEnabled(cacheable=true)
    public static Account getAccountWithContacts(Id accountId) {
        if (accountId == null) {
            return null;
        }
        
        List<Account> accounts = [
            SELECT Id, Name, Industry,
                   (SELECT Id, Name, Email, Phone FROM Contacts ORDER BY CreatedDate DESC LIMIT 50)
            FROM Account
            WHERE Id = :accountId
            WITH USER_MODE
        ];
        
        if (accounts.isEmpty()) {
            throw new AuraHandledException('Account not found');
        }
        return accounts[0];
    }
}
