trigger OpportunityPipelineTrigger_Bad on Opportunity (after insert, after update, after delete, after undelete) {
    // The previous developer wanted the nightly rollup to be "eventually correct".
    Database.executeBatch(new OpenPipelineRollupBatch_Bad(), 200);
}
