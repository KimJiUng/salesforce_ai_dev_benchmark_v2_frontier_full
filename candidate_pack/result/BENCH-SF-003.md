# BENCH-SF-003 - OpportunityDiscountService Test Class

## 1. Test class

```apex
@IsTest
private class OpportunityDiscountServiceTest {
    @TestSetup
    static void setupData() {
        Account a = new Account(Name = 'Discount Test Account');
        insert a;

        insert new List<Opportunity>{
            new Opportunity(Name = 'Standard Opp', StageName = 'Prospecting', CloseDate = Date.today().addDays(10), Amount = 1000, AccountId = a.Id),
            new Opportunity(Name = 'Null Amount Opp', StageName = 'Prospecting', CloseDate = Date.today().addDays(10), Amount = null, AccountId = a.Id),
            new Opportunity(Name = 'Boundary Opp', StageName = 'Prospecting', CloseDate = Date.today().addDays(10), Amount = 2000, AccountId = a.Id)
        };
    }

    @IsTest
    static void appliesValidDiscount() {
        Opportunity opp = [SELECT Id, Amount FROM Opportunity WHERE Name = 'Standard Opp' LIMIT 1];

        Test.startTest();
        OpportunityDiscountService.applyDiscount(new List<Id>{ opp.Id }, 0.10);
        Test.stopTest();

        Opportunity refreshed = [SELECT Discount__c FROM Opportunity WHERE Id = :opp.Id];
        System.assertEquals(100, refreshed.Discount__c);
    }

    @IsTest
    static void supportsUpperBoundary() {
        Opportunity opp = [SELECT Id, Amount FROM Opportunity WHERE Name = 'Boundary Opp' LIMIT 1];

        OpportunityDiscountService.applyDiscount(new List<Id>{ opp.Id }, 0.50);

        Opportunity refreshed = [SELECT Discount__c FROM Opportunity WHERE Id = :opp.Id];
        System.assertEquals(1000, refreshed.Discount__c);
    }

    @IsTest
    static void nullAmountSetsDiscountToZero() {
        Opportunity opp = [SELECT Id FROM Opportunity WHERE Name = 'Null Amount Opp' LIMIT 1];

        OpportunityDiscountService.applyDiscount(new List<Id>{ opp.Id }, 0.25);

        Opportunity refreshed = [SELECT Discount__c FROM Opportunity WHERE Id = :opp.Id];
        System.assertEquals(0, refreshed.Discount__c);
    }

    @IsTest
    static void emptyAndNullInputsReturnWithoutDml() {
        Integer dmlBefore = Limits.getDmlStatements();
        OpportunityDiscountService.applyDiscount(null, 0.10);
        OpportunityDiscountService.applyDiscount(new List<Id>(), 0.10);
        System.assertEquals(dmlBefore, Limits.getDmlStatements());
    }

    @IsTest
    static void rejectsInvalidPercentValues() {
        Opportunity opp = [SELECT Id FROM Opportunity WHERE Name = 'Standard Opp' LIMIT 1];

        for (Decimal invalidPercent : new List<Decimal>{ null, -0.01, 0.51 }) {
            Boolean thrown = false;
            try {
                OpportunityDiscountService.applyDiscount(new List<Id>{ opp.Id }, invalidPercent);
            } catch (AuraHandledException e) {
                thrown = true;
                System.assert(e.getMessage().contains('between 0 and 0.50'));
            }
            System.assertEquals(true, thrown, 'Expected validation failure for percent ' + invalidPercent);
        }
    }

    @IsTest
    static void bulkTwoHundredIsGovernorSafe() {
        Account a = new Account(Name = 'Bulk Discount Account');
        insert a;

        List<Opportunity> opps = new List<Opportunity>();
        for (Integer i = 0; i < 200; i++) {
            opps.add(new Opportunity(
                Name = 'Bulk Opp ' + i,
                StageName = 'Prospecting',
                CloseDate = Date.today().addDays(20),
                Amount = 100,
                AccountId = a.Id
            ));
        }
        insert opps;

        List<Id> ids = new List<Id>();
        for (Opportunity opp : opps) {
            ids.add(opp.Id);
        }

        Test.startTest();
        Integer queriesBefore = Limits.getQueries();
        Integer dmlBefore = Limits.getDmlStatements();
        OpportunityDiscountService.applyDiscount(ids, 0.20);
        Integer queryDelta = Limits.getQueries() - queriesBefore;
        Integer dmlDelta = Limits.getDmlStatements() - dmlBefore;
        Test.stopTest();

        System.assert(queryDelta <= 1, 'Service should query opportunities once.');
        System.assert(dmlDelta <= 1, 'Service should update opportunities once.');

        for (Opportunity refreshed : [
            SELECT Discount__c
            FROM Opportunity
            WHERE Id IN :ids
        ]) {
            System.assertEquals(20, refreshed.Discount__c);
        }
    }
}
```

## 2. Method coverage summary

- `appliesValidDiscount`: verifies normal percent calculation.
- `supportsUpperBoundary`: verifies `0.50` is accepted.
- `nullAmountSetsDiscountToZero`: verifies null `Amount` produces zero discount.
- `emptyAndNullInputsReturnWithoutDml`: verifies guard clauses do not consume DML.
- `rejectsInvalidPercentValues`: verifies null, negative, and over-bound percent validation.
- `bulkTwoHundredIsGovernorSafe`: verifies bulk behavior and low query/DML count.

## 3. Production code improvement suggestions

- Consider de-duplicating `opportunityIds` before querying.
- Consider `Database.update(opps, false)` plus error reporting if partial success is desired.
- If used by LWC, perform CRUD/FLS checks or execute user-mode DML where appropriate.
