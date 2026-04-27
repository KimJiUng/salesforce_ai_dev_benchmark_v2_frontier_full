/**
 * Service that performs the side effects for escalated High-priority Cases.
 * Stateless and bulk-safe. SOQL/DML are kept outside loops.
 */
public with sharing class EscalationService {

    public static void process(List<Case> qualifyingCases) {
        if (qualifyingCases == null || qualifyingCases.isEmpty()) {
            return;
        }

        Date today    = Date.today();
        Date tomorrow = today.addDays(1);

        // 1) Build distinct AccountIds + Task list in a single pass.
        Set<Id>    accountIds = new Set<Id>();
        List<Task> tasks      = new List<Task>();
        for (Case c : qualifyingCases) {
            if (c.AccountId != null) {
                accountIds.add(c.AccountId);
            }
            tasks.add(new Task(
                Subject      = CaseTriggerHandler.SUBJECT,
                WhatId       = c.Id,
                OwnerId      = c.OwnerId,
                ActivityDate = tomorrow
            ));
        }

        // 2) Update Account.Last_Escalated_Case_Date__c in bulk (one DML).
        if (!accountIds.isEmpty()) {
            List<Account> toUpdate = new List<Account>();
            for (Id accId : accountIds) {
                toUpdate.add(new Account(
                    Id = accId,
                    Last_Escalated_Case_Date__c = today
                ));
            }
            // allOrNone=false so a single failing Account doesn't poison the trigger;
            // failures are surfaced via SaveResult and could be logged in production.
            Database.update(toUpdate, false);
        }

        // 3) Create the Tasks (one DML).
        if (!tasks.isEmpty()) {
            Database.insert(tasks, false);
        }
    }
}
