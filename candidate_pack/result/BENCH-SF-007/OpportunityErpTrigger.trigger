trigger OpportunityErpTrigger on Opportunity (after insert, after update) {
    OpportunityErpDispatcher.dispatch(Trigger.new, Trigger.oldMap);
}
