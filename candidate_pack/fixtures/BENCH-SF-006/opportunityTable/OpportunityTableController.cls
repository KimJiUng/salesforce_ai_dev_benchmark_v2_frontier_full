public with sharing class OpportunityTableController {
    @AuraEnabled(cacheable=true)
    public static List<Opportunity> getOpenOpportunities() {
        return [
            SELECT Id, Name, StageName, Amount
            FROM Opportunity
            WHERE IsClosed = false
            ORDER BY CreatedDate DESC
            LIMIT 50
        ];
    }
}
