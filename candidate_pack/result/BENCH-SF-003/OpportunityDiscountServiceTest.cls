/**
 * Tests for OpportunityDiscountService.
 *
 * @testSetup is intentionally NOT used: every test needs a different shape of data
 * (varying Amount values, including null; bulk vs single), and @testSetup data
 * applies to ALL tests in the class causing cross-test coupling. Building data
 * inside each test method keeps the tests self-contained and IsParallel-safe.
 */
@IsTest(IsParallel=true)
private class OpportunityDiscountServiceTest {

    private static Opportunity newOpp(String name, Decimal amount) {
        return new Opportunity(
            Name      = name,
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(30),
            Amount    = amount
        );
    }

    @IsTest
    static void appliesPercent_toPositiveAmount() {
        Opportunity o = newOpp('p1', 1000);
        insert o;

        Test.startTest();
        OpportunityDiscountService.applyDiscount(new List<Id>{ o.Id }, 0.10);
        Test.stopTest();

        Opportunity refreshed = [SELECT Discount__c FROM Opportunity WHERE Id = :o.Id];
        System.assertEquals(100, refreshed.Discount__c, '10% of 1000');
    }

    @IsTest
    static void boundary_zeroPercent_setsZero() {
        Opportunity o = newOpp('p2', 500);
        insert o;
        OpportunityDiscountService.applyDiscount(new List<Id>{ o.Id }, 0);
        Opportunity refreshed = [SELECT Discount__c FROM Opportunity WHERE Id = :o.Id];
        System.assertEquals(0, refreshed.Discount__c);
    }

    @IsTest
    static void boundary_50Percent_isAccepted() {
        Opportunity o = newOpp('p3', 200);
        insert o;
        OpportunityDiscountService.applyDiscount(new List<Id>{ o.Id }, 0.50);
        Opportunity refreshed = [SELECT Discount__c FROM Opportunity WHERE Id = :o.Id];
        System.assertEquals(100, refreshed.Discount__c, 'inclusive upper bound');
    }

    @IsTest
    static void invalidPercent_above50_throws() {
        Opportunity o = newOpp('p4', 100);
        insert o;
        Boolean thrown = false;
        try {
            OpportunityDiscountService.applyDiscount(new List<Id>{ o.Id }, 0.51);
        } catch (AuraHandledException ahe) {
            thrown = true;
        }
        System.assert(thrown, '>50% must be rejected');
    }

    @IsTest
    static void invalidPercent_negative_throws() {
        Opportunity o = newOpp('p5', 100);
        insert o;
        Boolean thrown = false;
        try {
            OpportunityDiscountService.applyDiscount(new List<Id>{ o.Id }, -0.01);
        } catch (AuraHandledException ahe) {
            thrown = true;
        }
        System.assert(thrown, 'negative must be rejected');
    }

    @IsTest
    static void invalidPercent_null_throws() {
        Opportunity o = newOpp('p6', 100);
        insert o;
        Boolean thrown = false;
        try {
            OpportunityDiscountService.applyDiscount(new List<Id>{ o.Id }, null);
        } catch (AuraHandledException ahe) {
            thrown = true;
        }
        System.assert(thrown, 'null percent must be rejected');
    }

    @IsTest
    static void emptyAndNullInputIds_areNoOps() {
        // Should not throw, should not query.
        Integer soqlBefore = Limits.getQueries();
        OpportunityDiscountService.applyDiscount(null, 0.10);
        OpportunityDiscountService.applyDiscount(new List<Id>(), 0.10);
        System.assertEquals(soqlBefore, Limits.getQueries(),
            'no SOQL when input is empty/null');
    }

    @IsTest
    static void amountNull_setsDiscountZero() {
        Opportunity o = newOpp('p7', null);
        insert o;
        OpportunityDiscountService.applyDiscount(new List<Id>{ o.Id }, 0.10);
        Opportunity refreshed = [SELECT Discount__c FROM Opportunity WHERE Id = :o.Id];
        System.assertEquals(0, refreshed.Discount__c, 'null Amount -> 0 discount');
    }

    @IsTest
    static void bulk_200_processedInSingleSoqlAndDml() {
        List<Opportunity> opps = new List<Opportunity>();
        for (Integer i = 0; i < 200; i++) {
            opps.add(newOpp('bulk-' + i, 100 + i));
        }
        insert opps;
        List<Id> ids = new List<Id>();
        for (Opportunity o : opps) ids.add(o.Id);

        Integer soqlBefore = Limits.getQueries();
        Integer dmlBefore  = Limits.getDmlStatements();

        Test.startTest();
        OpportunityDiscountService.applyDiscount(ids, 0.10);
        Test.stopTest();

        System.assertEquals(soqlBefore + 1, Limits.getQueries(),  'one SOQL for the whole bulk');
        System.assertEquals(dmlBefore  + 1, Limits.getDmlStatements(), 'one DML for the whole bulk');

        Map<Id, Opportunity> byId = new Map<Id, Opportunity>(
            [SELECT Id, Amount, Discount__c FROM Opportunity WHERE Id IN :ids]
        );
        for (Opportunity o : byId.values()) {
            System.assertEquals(o.Amount * 0.10, o.Discount__c);
        }
    }
}
