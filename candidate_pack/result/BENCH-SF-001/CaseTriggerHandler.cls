/**
 * Thin handler dispatched from CaseTrigger. Selects Cases that just transitioned
 * (or were inserted) to Status='Escalated' AND Priority='High'.
 *
 * Side effects:
 *  - Updates Account.Last_Escalated_Case_Date__c to TODAY (deduped per AccountId).
 *  - Creates a follow-up Task per qualifying Case for the Case Owner.
 *
 * Bulk safe: aggregates work in collections, performs at most 1 SOQL/2 DMLs
 * regardless of trigger size.
 */
public with sharing class CaseTriggerHandler {

    @TestVisible private static final String SUBJECT       = 'Follow up escalated case';
    @TestVisible private static final String STATUS_ESC    = 'Escalated';
    @TestVisible private static final String PRIORITY_HIGH = 'High';

    public static void handleAfterInsertUpdate(List<Case> newList, Map<Id, Case> oldMap) {
        if (newList == null || newList.isEmpty()) {
            return;
        }
        EscalationService.process(filterQualifying(newList, oldMap));
    }

    /**
     * insert: every Case with Escalated + High qualifies.
     * update: only the Cases whose Status moved INTO 'Escalated' from a different value
     *         (and that are currently Priority=High).
     */
    private static List<Case> filterQualifying(List<Case> newList, Map<Id, Case> oldMap) {
        List<Case> qualifying = new List<Case>();
        for (Case c : newList) {
            if (c.Status != STATUS_ESC || c.Priority != PRIORITY_HIGH) {
                continue;
            }
            if (oldMap == null) {
                qualifying.add(c); // insert
            } else {
                Case prev = oldMap.get(c.Id);
                if (prev != null && prev.Status != STATUS_ESC) {
                    qualifying.add(c); // status transitioned to Escalated
                }
            }
        }
        return qualifying;
    }
}
