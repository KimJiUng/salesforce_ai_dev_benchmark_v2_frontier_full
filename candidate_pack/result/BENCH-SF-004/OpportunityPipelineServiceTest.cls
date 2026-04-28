@isTest
private class OpportunityPipelineServiceTest {
    
    @testSetup
    static void setup() {
        List<Account> accounts = new List<Account>();
        accounts.add(new Account(Name = 'Test Acc 1'));
        accounts.add(new Account(Name = 'Test Acc 2'));
        insert accounts;
    }
    
    @isTest
    static void testInsertUpdateDeleteUndelete() {
        List<Account> accs = [SELECT Id FROM Account ORDER BY Name];
        Account acc1 = accs[0];
        Account acc2 = accs[1];
        
        // 1. Insert
        Opportunity opp = new Opportunity(
            Name = 'Test Opp', AccountId = acc1.Id, StageName = 'Prospecting', CloseDate = Date.today(), Amount = 100
        );
        Test.startTest();
        insert opp;
        
        System.assertEquals(100, [SELECT Open_Pipeline__c FROM Account WHERE Id = :acc1.Id].Open_Pipeline__c);
        
        // 2. Update Amount
        opp.Amount = 200;
        update opp;
        System.assertEquals(200, [SELECT Open_Pipeline__c FROM Account WHERE Id = :acc1.Id].Open_Pipeline__c);
        
        // 3. Update AccountId (Reparenting)
        opp.AccountId = acc2.Id;
        update opp;
        System.assertEquals(0, [SELECT Open_Pipeline__c FROM Account WHERE Id = :acc1.Id].Open_Pipeline__c);
        System.assertEquals(200, [SELECT Open_Pipeline__c FROM Account WHERE Id = :acc2.Id].Open_Pipeline__c);
        
        // 4. Update to Closed
        opp.StageName = 'Closed Won';
        update opp;
        System.assertEquals(0, [SELECT Open_Pipeline__c FROM Account WHERE Id = :acc2.Id].Open_Pipeline__c);
        
        // 5. Delete
        opp.StageName = 'Prospecting';
        update opp; // Acc2 is back to 200
        delete opp;
        System.assertEquals(0, [SELECT Open_Pipeline__c FROM Account WHERE Id = :acc2.Id].Open_Pipeline__c);
        
        // 6. Undelete
        undelete opp;
        System.assertEquals(200, [SELECT Open_Pipeline__c FROM Account WHERE Id = :acc2.Id].Open_Pipeline__c);
        Test.stopTest();
    }
    
    @isTest
    static void testBulkOperations() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        List<Opportunity> opps = new List<Opportunity>();
        
        for (Integer i = 0; i < 250; i++) {
            opps.add(new Opportunity(
                Name = 'Bulk ' + i, AccountId = acc.Id, StageName = 'Prospecting', CloseDate = Date.today(), Amount = 10
            ));
        }
        
        Test.startTest();
        insert opps; // 250 records
        Test.stopTest();
        
        Account updatedAcc = [SELECT Open_Pipeline__c FROM Account WHERE Id = :acc.Id];
        System.assertEquals(2500, updatedAcc.Open_Pipeline__c, 'Bulk insert should compute correctly');
        
        // Check queries limit in test output
        System.assert(Limits.getQueries() < Limits.getLimitQueries(), 'SOQL limits are safe');
        System.assert(Limits.getDmlStatements() < Limits.getLimitDmlStatements(), 'DML limits are safe');
    }
}
