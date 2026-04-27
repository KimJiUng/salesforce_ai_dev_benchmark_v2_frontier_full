@IsTest(IsParallel=true)
private class OpportunityTriggerTest {

    private static Account newAccount(String name) {
        return new Account(Name = name);
    }

    private static Opportunity newOpp(Id accId, String name, Decimal amt, Boolean closed) {
        return new Opportunity(
            Name      = name,
            AccountId = accId,
            Amount    = amt,
            CloseDate = Date.today().addDays(30),
            StageName = closed ? 'Closed Lost' : 'Prospecting'
        );
    }

    @IsTest
    static void insert_aggregatesOpenPipeline() {
        Account a = newAccount('A1'); insert a;

        Test.startTest();
        insert new List<Opportunity>{
            newOpp(a.Id, 'o1', 100, false),
            newOpp(a.Id, 'o2', 250, false),
            newOpp(a.Id, 'o3', 999, true)   // closed -> excluded
        };
        Test.stopTest();

        Account refreshed = [SELECT Open_Pipeline__c FROM Account WHERE Id = :a.Id];
        System.assertEquals(350, refreshed.Open_Pipeline__c);
    }

    @IsTest
    static void update_amountChange_recalculates() {
        Account a = newAccount('A2'); insert a;
        Opportunity o = newOpp(a.Id, 'o', 100, false); insert o;
        System.assertEquals(100, [SELECT Open_Pipeline__c FROM Account WHERE Id = :a.Id].Open_Pipeline__c);

        Test.startTest();
        o.Amount = 400; update o;
        Test.stopTest();

        System.assertEquals(400, [SELECT Open_Pipeline__c FROM Account WHERE Id = :a.Id].Open_Pipeline__c);
    }

    @IsTest
    static void update_reparent_recalculatesBothAccounts() {
        Account a1 = newAccount('A3'); Account a2 = newAccount('A4');
        insert new List<Account>{ a1, a2 };
        Opportunity o = newOpp(a1.Id, 'o', 500, false); insert o;

        Test.startTest();
        o.AccountId = a2.Id; update o;
        Test.stopTest();

        Map<Id, Account> byId = new Map<Id, Account>(
            [SELECT Id, Open_Pipeline__c FROM Account WHERE Id IN (:a1.Id, :a2.Id)]
        );
        System.assertEquals(0,   byId.get(a1.Id).Open_Pipeline__c);
        System.assertEquals(500, byId.get(a2.Id).Open_Pipeline__c);
    }

    @IsTest
    static void delete_thenUndelete_returnsToOriginal() {
        Account a = newAccount('A5'); insert a;
        Opportunity o = newOpp(a.Id, 'o', 200, false); insert o;
        System.assertEquals(200, [SELECT Open_Pipeline__c FROM Account WHERE Id = :a.Id].Open_Pipeline__c);

        Test.startTest();
        delete o;
        System.assertEquals(0, [SELECT Open_Pipeline__c FROM Account WHERE Id = :a.Id].Open_Pipeline__c);
        undelete o;
        Test.stopTest();
        System.assertEquals(200, [SELECT Open_Pipeline__c FROM Account WHERE Id = :a.Id].Open_Pipeline__c);
    }

    @IsTest
    static void bulk_200_governorSafe() {
        Account a = newAccount('A6'); insert a;
        List<Opportunity> opps = new List<Opportunity>();
        for (Integer i = 0; i < 200; i++) opps.add(newOpp(a.Id, 'b-' + i, 10, false));

        Test.startTest();
        Integer soqlBefore = Limits.getQueries();
        Integer dmlBefore  = Limits.getDmlStatements();
        insert opps;
        Integer soqlUsed = Limits.getQueries() - soqlBefore;
        Integer dmlUsed  = Limits.getDmlStatements() - dmlBefore;
        Test.stopTest();

        // 1 DML for the inserts above, plus our handler should add at most 1 update
        System.assert(soqlUsed <= 4, 'should NOT scale per-row: ' + soqlUsed);
        System.assert(dmlUsed  <= 3, 'should NOT scale per-row: ' + dmlUsed);
        System.assertEquals(2000, [SELECT Open_Pipeline__c FROM Account WHERE Id = :a.Id].Open_Pipeline__c);
    }

    @IsTest
    static void noOpUpdate_doesNotTouchAccount() {
        Account a = newAccount('A7'); insert a;
        Opportunity o = newOpp(a.Id, 'o', 100, false); insert o;
        a = [SELECT Id, Open_Pipeline__c, LastModifiedDate FROM Account WHERE Id = :a.Id];
        Datetime stamp = a.LastModifiedDate;

        Test.startTest();
        o.Description = 'unrelated edit';
        update o;
        Test.stopTest();

        Account after = [SELECT LastModifiedDate FROM Account WHERE Id = :a.Id];
        System.assertEquals(stamp, after.LastModifiedDate,
            'unrelated Opportunity edit should not lock/touch Account');
    }
}
