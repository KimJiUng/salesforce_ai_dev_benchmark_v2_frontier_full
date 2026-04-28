public inherited sharing class OpportunityPipelineService {
    
    public static void updateAccountOpenPipeline(Set<Id> accountIds) {
        if (accountIds == null || accountIds.isEmpty()) {
            return;
        }
        
        // Initialize all accounts with 0
        Map<Id, Account> accountsToUpdate = new Map<Id, Account>();
        for (Id accId : accountIds) {
            accountsToUpdate.put(accId, new Account(
                Id = accId,
                Open_Pipeline__c = 0
            ));
        }
        
        // Query aggregated open pipeline amounts
        for (AggregateResult ar : [
            SELECT AccountId, SUM(Amount) totalAmount
            FROM Opportunity
            WHERE AccountId IN :accountIds
            AND IsClosed = false
            GROUP BY AccountId
        ]) {
            Id accId = (Id) ar.get('AccountId');
            Decimal total = (Decimal) ar.get('totalAmount');
            accountsToUpdate.get(accId).Open_Pipeline__c = (total != null) ? total : 0;
        }
        
        // Perform single DML update
        if (!accountsToUpdate.isEmpty()) {
            update accountsToUpdate.values();
        }
    }
}
