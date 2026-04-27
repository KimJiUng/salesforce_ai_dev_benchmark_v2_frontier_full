/**
 * Thin handler — extracts the affected AccountIds in the smallest possible set
 * and delegates aggregation to OpenPipelineRollupService.
 *
 * Handles AccountId reparenting: both old and new AccountIds are recalculated.
 */
public with sharing class OpportunityTriggerHandler {

    public static void handle() {
        Set<Id> accountIds = new Set<Id>();

        if (Trigger.isInsert || Trigger.isUndelete) {
            for (Opportunity o : (List<Opportunity>) Trigger.new) {
                if (o.AccountId != null) accountIds.add(o.AccountId);
            }
        } else if (Trigger.isDelete) {
            for (Opportunity o : (List<Opportunity>) Trigger.old) {
                if (o.AccountId != null) accountIds.add(o.AccountId);
            }
        } else if (Trigger.isUpdate) {
            Map<Id, Opportunity> oldMap = (Map<Id, Opportunity>) Trigger.oldMap;
            for (Opportunity o : (List<Opportunity>) Trigger.new) {
                Opportunity prev = oldMap.get(o.Id);
                if (changedRollupRelevant(o, prev)) {
                    if (o.AccountId    != null) accountIds.add(o.AccountId);
                    if (prev.AccountId != null) accountIds.add(prev.AccountId);
                }
            }
        }

        if (!accountIds.isEmpty()) {
            OpenPipelineRollupService.recalc(accountIds);
        }
    }

    /**
     * Skip recalculation when neither IsClosed, Amount nor AccountId changed —
     * avoids spurious row locks on Account from unrelated edits (Description, etc.).
     */
    @TestVisible
    private static Boolean changedRollupRelevant(Opportunity o, Opportunity prev) {
        return o.AccountId != prev.AccountId
            || o.Amount    != prev.Amount
            || o.IsClosed  != prev.IsClosed;
    }
}
