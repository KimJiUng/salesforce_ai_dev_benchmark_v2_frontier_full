Snippet A:
public class LeadTriggerGuard { public static Boolean hasRun = false; }
trigger LeadTrigger on Lead (after insert, after update) {
    if (LeadTriggerGuard.hasRun) return;
    LeadTriggerGuard.hasRun = true;
    for (Lead l : Trigger.new) { update new Lead(Id = l.Id, Status = 'Assigned'); }
}

Snippet B:
for (Case c : Trigger.new) {
    Contract con = [SELECT Id FROM Contract WHERE AccountId = :c.AccountId AND Status = 'Activated' LIMIT 1];
    Asset a = [SELECT Id FROM Asset WHERE AccountId = :c.AccountId LIMIT 1];
}

Snippet C:
@future(callout=true)
public static void sendWorkOrder(Id workOrderId) {
    // posts to external system, no idempotency key, no logging
}
