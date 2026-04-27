public with sharing class OpportunityDiscountService {
    public static void applyDiscount(List<Id> opportunityIds, Decimal percent) {
        if (opportunityIds == null || opportunityIds.isEmpty()) {
            return;
        }
        if (percent == null || percent < 0 || percent > 0.50) {
            throw new AuraHandledException('Discount percent must be between 0 and 0.50');
        }

        List<Opportunity> opps = [
            SELECT Id, Amount, Discount__c
            FROM Opportunity
            WHERE Id IN :opportunityIds
        ];

        for (Opportunity opp : opps) {
            if (opp.Amount == null) {
                opp.Discount__c = 0;
            } else {
                opp.Discount__c = opp.Amount * percent;
            }
        }
        update opps;
    }
}
