@isTest
private class OpportunityDiscountServiceTest {
    
    @isTest
    static void testApplyDiscountSuccess() {
        Opportunity opp = new Opportunity(Name='Test Opp', StageName='Prospecting', CloseDate=Date.today(), Amount=1000);
        insert opp;
        
        Test.startTest();
        OpportunityDiscountService.applyDiscount(new List<Id>{opp.Id}, 0.20);
        Test.stopTest();
        
        Opportunity updatedOpp = [SELECT Discount__c FROM Opportunity WHERE Id = :opp.Id];
        System.assertEquals(200, updatedOpp.Discount__c, 'Discount should be 20% of 1000');
    }
    
    @isTest
    static void testApplyDiscountAmountNull() {
        Opportunity opp = new Opportunity(Name='Test Null', StageName='Prospecting', CloseDate=Date.today(), Amount=null);
        insert opp;
        
        Test.startTest();
        OpportunityDiscountService.applyDiscount(new List<Id>{opp.Id}, 0.20);
        Test.stopTest();
        
        Opportunity updatedOpp = [SELECT Discount__c FROM Opportunity WHERE Id = :opp.Id];
        System.assertEquals(0, updatedOpp.Discount__c, 'Discount should be 0 when Amount is null');
    }
    
    @isTest
    static void testApplyDiscountInvalidPercentLow() {
        Opportunity opp = new Opportunity(Name='Test Low', StageName='Prospecting', CloseDate=Date.today(), Amount=1000);
        insert opp;
        
        Test.startTest();
        try {
            OpportunityDiscountService.applyDiscount(new List<Id>{opp.Id}, -0.1);
            System.assert(false, 'Exception should be thrown for negative percent');
        } catch (AuraHandledException e) {
            System.assert(e.getMessage().contains('Discount percent must be between 0 and 0.50'), 'Correct error message');
        }
        Test.stopTest();
    }
    
    @isTest
    static void testApplyDiscountInvalidPercentHigh() {
        Opportunity opp = new Opportunity(Name='Test High', StageName='Prospecting', CloseDate=Date.today(), Amount=1000);
        insert opp;
        
        Test.startTest();
        try {
            OpportunityDiscountService.applyDiscount(new List<Id>{opp.Id}, 0.60);
            System.assert(false, 'Exception should be thrown for percent > 0.50');
        } catch (AuraHandledException e) {
            System.assert(e.getMessage().contains('Discount percent must be between 0 and 0.50'), 'Correct error message');
        }
        Test.stopTest();
    }
    
    @isTest
    static void testBulkOpps() {
        List<Opportunity> opps = new List<Opportunity>();
        for (Integer i = 0; i < 200; i++) {
            opps.add(new Opportunity(Name='Bulk ' + i, StageName='Prospecting', CloseDate=Date.today(), Amount=100));
        }
        insert opps;
        
        List<Id> oppIds = new List<Id>();
        for (Opportunity o : opps) {
            oppIds.add(o.Id);
        }
        
        Test.startTest();
        OpportunityDiscountService.applyDiscount(oppIds, 0.10);
        Test.stopTest();
        
        List<Opportunity> updatedOpps = [SELECT Discount__c FROM Opportunity WHERE Id IN :oppIds];
        for (Opportunity o : updatedOpps) {
            System.assertEquals(10, o.Discount__c, 'Bulk discount 10 applied correctly');
        }
    }
}
