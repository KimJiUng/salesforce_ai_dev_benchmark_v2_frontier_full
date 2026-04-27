public with sharing class StrategicRollupQueueable implements Queueable {

    private static final Integer CHUNK = 100;

    public void execute(QueueableContext qc) {
        List<Rollup_Recalculation_Request__c> reqs = [
            SELECT Id, Account__c
            FROM   Rollup_Recalculation_Request__c
            WHERE  Status__c = 'Pending'
              AND  Account__r.Strategic__c = true
            LIMIT  :CHUNK
            FOR UPDATE
        ];
        if (reqs.isEmpty()) return;

        Set<Id> accIds = new Set<Id>();
        for (Rollup_Recalculation_Request__c r : reqs) accIds.add(r.Account__c);

        OpenPipelineRollupCalculator.recalc(accIds);

        for (Rollup_Recalculation_Request__c r : reqs) r.Status__c = 'Done';
        Database.update(reqs, false);

        Integer remaining = [
            SELECT COUNT() FROM Rollup_Recalculation_Request__c
            WHERE Status__c = 'Pending' AND Account__r.Strategic__c = true
        ];
        if (remaining > 0 && !Test.isRunningTest()) {
            System.enqueueJob(new StrategicRollupQueueable());
        }
    }
}
