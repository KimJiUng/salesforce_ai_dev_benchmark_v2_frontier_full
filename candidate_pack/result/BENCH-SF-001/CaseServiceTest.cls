@isTest
private class CaseServiceTest {
    
    @testSetup
    static void setup() {
        Account acc = new Account(Name = 'Test Account');
        insert acc;
    }
    
    @isTest
    static void testInsertEscalatedHigh() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        
        Test.startTest();
        Case c = new Case(
            AccountId = acc.Id,
            Status = 'Escalated',
            Priority = 'High',
            Subject = 'Test Insert'
        );
        insert c;
        Test.stopTest();
        
        Account updatedAcc = [SELECT Last_Escalated_Case_Date__c FROM Account WHERE Id = :acc.Id];
        System.assertEquals(Date.today(), updatedAcc.Last_Escalated_Case_Date__c, 'Account Date should be updated');
        
        List<Task> tasks = [SELECT Id, Subject, WhatId, ActivityDate FROM Task WHERE WhatId = :c.Id];
        System.assertEquals(1, tasks.size(), 'One Task should be created');
        System.assertEquals('Follow up escalated case', tasks[0].Subject);
        System.assertEquals(Date.today().addDays(1), tasks[0].ActivityDate);
    }
    
    @isTest
    static void testUpdateToEscalatedHigh() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Case c = new Case(
            AccountId = acc.Id,
            Status = 'New',
            Priority = 'High',
            Subject = 'Test Update'
        );
        insert c;
        
        // Assert no task yet
        System.assertEquals(0, [SELECT COUNT() FROM Task WHERE WhatId = :c.Id]);
        
        Test.startTest();
        c.Status = 'Escalated';
        update c;
        Test.stopTest();
        
        Account updatedAcc = [SELECT Last_Escalated_Case_Date__c FROM Account WHERE Id = :acc.Id];
        System.assertEquals(Date.today(), updatedAcc.Last_Escalated_Case_Date__c, 'Account Date should be updated');
        
        List<Task> tasks = [SELECT Id FROM Task WHERE WhatId = :c.Id];
        System.assertEquals(1, tasks.size(), 'Task should be created on update');
    }
    
    @isTest
    static void testConditionNotMet() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        
        Test.startTest();
        Case c = new Case(
            AccountId = acc.Id,
            Status = 'Escalated',
            Priority = 'Medium',
            Subject = 'Test Not Met'
        );
        insert c;
        Test.stopTest();
        
        Account updatedAcc = [SELECT Last_Escalated_Case_Date__c FROM Account WHERE Id = :acc.Id];
        System.assertEquals(null, updatedAcc.Last_Escalated_Case_Date__c, 'Account Date should NOT be updated');
        
        List<Task> tasks = [SELECT Id FROM Task WHERE WhatId = :c.Id];
        System.assertEquals(0, tasks.size(), 'No Task should be created');
    }
    
    @isTest
    static void testBulkCases() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        List<Case> cases = new List<Case>();
        
        for (Integer i = 0; i < 200; i++) {
            cases.add(new Case(
                AccountId = acc.Id,
                Status = 'Escalated',
                Priority = 'High',
                Subject = 'Bulk ' + i
            ));
        }
        
        Test.startTest();
        insert cases;
        Test.stopTest();
        
        Account updatedAcc = [SELECT Last_Escalated_Case_Date__c FROM Account WHERE Id = :acc.Id];
        System.assertEquals(Date.today(), updatedAcc.Last_Escalated_Case_Date__c, 'Account Date should be updated for bulk');
        
        List<Task> tasks = [SELECT Id FROM Task WHERE WhatId IN :cases];
        System.assertEquals(200, tasks.size(), '200 Tasks should be created');
    }
}
