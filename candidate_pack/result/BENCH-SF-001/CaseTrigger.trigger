trigger CaseTrigger on Case (after insert, after update) {
    if (Trigger.isAfter) {
        if (Trigger.isInsert) {
            CaseService.handleAfterInsert(Trigger.new);
        }
        if (Trigger.isUpdate) {
            CaseService.handleAfterUpdate(Trigger.new, Trigger.oldMap);
        }
    }
}
