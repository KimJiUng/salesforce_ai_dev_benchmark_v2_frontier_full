trigger OpportunityTrigger on Opportunity (after update) {
    List<Id> wonOppIds = new List<Id>();
    for (Opportunity opp : Trigger.new) {
        Opportunity oldOpp = Trigger.oldMap.get(opp.Id);
        // Closed Won으로 전이된 경우에만 식별
        if (opp.StageName == 'Closed Won' && oldOpp.StageName != 'Closed Won') {
            wonOppIds.add(opp.Id);
        }
    }
    
    if (!wonOppIds.isEmpty()) {
        // Trigger에서 직접 callout할 수 없으므로 비동기 Queueable로 위임
        System.enqueueJob(new OrderSyncQueueable(wonOppIds));
    }
}
