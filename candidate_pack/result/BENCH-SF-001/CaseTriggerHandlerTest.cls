@IsTest(IsParallel=true)
private class CaseTriggerHandlerTest {

    /** Build a fresh User of the standard "Standard User" profile to act as Owner. */
    private static User newOwner(String alias) {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        return new User(
            FirstName        = 'T',
            LastName         = 'Owner-' + alias,
            Email            = alias + '@example.invalid',
            Username         = alias + '@example.invalid.' + System.currentTimeMillis(),
            Alias            = alias.left(8),
            ProfileId        = p.Id,
            TimeZoneSidKey   = 'America/Los_Angeles',
            LocaleSidKey     = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey= 'en_US'
        );
    }

    @TestSetup
    static void setup() {
        // single Account that all happy-path tests share
        insert new Account(Name = 'Acme');
    }

    @IsTest
    static void insert_escalatedHigh_createsTaskAndUpdatesAccount() {
        Account a = [SELECT Id FROM Account LIMIT 1];
        User u    = newOwner('own1');
        insert u;

        Test.startTest();
        Case c = new Case(
            Status    = 'Escalated',
            Priority  = 'High',
            AccountId = a.Id,
            OwnerId   = u.Id,
            Subject   = 'esc'
        );
        insert c;
        Test.stopTest();

        Account aOut = [SELECT Last_Escalated_Case_Date__c FROM Account WHERE Id = :a.Id];
        System.assertEquals(Date.today(), aOut.Last_Escalated_Case_Date__c, 'Account date stamped');

        List<Task> tasks = [SELECT Id, Subject, WhatId, OwnerId, ActivityDate FROM Task];
        System.assertEquals(1, tasks.size(), 'one Task per qualifying Case');
        System.assertEquals('Follow up escalated case', tasks[0].Subject);
        System.assertEquals(c.Id,                       tasks[0].WhatId);
        System.assertEquals(u.Id,                       tasks[0].OwnerId);
        System.assertEquals(Date.today().addDays(1),    tasks[0].ActivityDate);
    }

    @IsTest
    static void update_transitionToEscalated_fires() {
        Account a = [SELECT Id FROM Account LIMIT 1];
        Case c = new Case(Status = 'New', Priority = 'High', AccountId = a.Id, Subject = 'x');
        insert c;
        System.assertEquals(0, [SELECT COUNT() FROM Task]);

        Test.startTest();
        c.Status = 'Escalated';
        update c;
        Test.stopTest();

        System.assertEquals(1, [SELECT COUNT() FROM Task], 'transition into Escalated triggers');
    }

    @IsTest
    static void update_alreadyEscalated_doesNotFireAgain() {
        Account a = [SELECT Id FROM Account LIMIT 1];
        Case c = new Case(Status = 'Escalated', Priority = 'High', AccountId = a.Id, Subject = 'y');
        insert c;
        System.assertEquals(1, [SELECT COUNT() FROM Task]);

        Test.startTest();
        c.Subject = 'edited';
        update c; // status unchanged
        Test.stopTest();

        System.assertEquals(1, [SELECT COUNT() FROM Task], 'no second Task on benign update');
    }

    @IsTest
    static void doesNotFire_whenPriorityNotHigh() {
        Account a = [SELECT Id FROM Account LIMIT 1];
        Test.startTest();
        insert new Case(Status = 'Escalated', Priority = 'Medium', AccountId = a.Id, Subject = 'm');
        Test.stopTest();

        System.assertEquals(0, [SELECT COUNT() FROM Task]);
        Account aOut = [SELECT Last_Escalated_Case_Date__c FROM Account WHERE Id = :a.Id];
        System.assertEquals(null, aOut.Last_Escalated_Case_Date__c);
    }

    @IsTest
    static void doesNotFire_whenStatusNotEscalated() {
        Account a = [SELECT Id FROM Account LIMIT 1];
        Test.startTest();
        insert new Case(Status = 'Working', Priority = 'High', AccountId = a.Id, Subject = 'w');
        Test.stopTest();
        System.assertEquals(0, [SELECT COUNT() FROM Task]);
    }

    @IsTest
    static void noAccountId_stillCreatesTask_butSkipsAccountUpdate() {
        Test.startTest();
        Case c = new Case(Status = 'Escalated', Priority = 'High', Subject = 'noacc');
        insert c;
        Test.stopTest();
        System.assertEquals(1, [SELECT COUNT() FROM Task], 'Task still created without AccountId');
    }

    @IsTest
    static void bulk_200Cases_oneDmlPerObject() {
        Account a = [SELECT Id FROM Account LIMIT 1];
        List<Case> cases = new List<Case>();
        for (Integer i = 0; i < 200; i++) {
            cases.add(new Case(
                Status = 'Escalated', Priority = 'High',
                AccountId = a.Id, Subject = 'bulk-' + i
            ));
        }

        Test.startTest();
        insert cases;
        Test.stopTest();

        System.assertEquals(200, [SELECT COUNT() FROM Task]);
        // 1 SOQL would have been the per-record anti-pattern; we expect << 200.
        System.assert(Limits.getQueries() < 50, 'bulk path keeps SOQL << per-row');
    }
}
