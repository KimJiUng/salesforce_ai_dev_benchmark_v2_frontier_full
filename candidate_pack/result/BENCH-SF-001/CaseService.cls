public inherited sharing class CaseService {
    
    public static void handleAfterInsert(List<Case> newCases) {
        List<Case> escalatedCases = new List<Case>();
        for (Case c : newCases) {
            if (c.Status == 'Escalated' && c.Priority == 'High') {
                escalatedCases.add(c);
            }
        }
        if (!escalatedCases.isEmpty()) {
            processEscalatedCases(escalatedCases);
        }
    }
    
    public static void handleAfterUpdate(List<Case> newCases, Map<Id, Case> oldMap) {
        List<Case> escalatedCases = new List<Case>();
        for (Case c : newCases) {
            Case oldCase = oldMap.get(c.Id);
            if (c.Status == 'Escalated' && c.Status != oldCase.Status && c.Priority == 'High') {
                escalatedCases.add(c);
            }
        }
        if (!escalatedCases.isEmpty()) {
            processEscalatedCases(escalatedCases);
        }
    }
    
    private static void processEscalatedCases(List<Case> casesToProcess) {
        Set<Id> accountIds = new Set<Id>();
        List<Task> tasksToInsert = new List<Task>();
        
        for (Case c : casesToProcess) {
            if (c.AccountId != null) {
                accountIds.add(c.AccountId);
            }
            tasksToInsert.add(new Task(
                Subject = 'Follow up escalated case',
                WhatId = c.Id,
                OwnerId = c.OwnerId,
                ActivityDate = Date.today().addDays(1)
            ));
        }
        
        List<Account> accountsToUpdate = new List<Account>();
        for (Id accId : accountIds) {
            accountsToUpdate.add(new Account(
                Id = accId,
                Last_Escalated_Case_Date__c = Date.today()
            ));
        }
        
        if (!accountsToUpdate.isEmpty()) {
            update accountsToUpdate;
        }
        if (!tasksToInsert.isEmpty()) {
            insert tasksToInsert;
        }
    }
}
