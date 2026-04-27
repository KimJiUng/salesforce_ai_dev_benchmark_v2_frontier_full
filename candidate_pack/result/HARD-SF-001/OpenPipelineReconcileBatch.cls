global with sharing class OpenPipelineReconcileBatch
        implements Database.Batchable<SObject>, Database.Stateful, Schedulable {

    @TestVisible private Integer processed = 0;
    @TestVisible private Integer failed    = 0;

    global void execute(SchedulableContext sc) {
        Database.executeBatch(this, 200);
    }

    global Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator([
            SELECT Id, Account__c
            FROM   Rollup_Recalculation_Request__c
            WHERE  Status__c IN ('Pending','Failed')
        ]);
    }

    global void execute(Database.BatchableContext bc,
                        List<Rollup_Recalculation_Request__c> scope) {
        Set<Id> accIds = new Set<Id>();
        for (Rollup_Recalculation_Request__c r : scope) accIds.add(r.Account__c);
        try {
            OpenPipelineRollupCalculator.recalc(accIds);
            for (Rollup_Recalculation_Request__c r : scope) r.Status__c = 'Done';
            Database.SaveResult[] sr = Database.update(scope, false);
            for (Database.SaveResult s : sr) (s.isSuccess() ? null : null);
            processed += scope.size();
        } catch (Exception e) {
            // mark scope as failed for retry; finish() can alert
            for (Rollup_Recalculation_Request__c r : scope) r.Status__c = 'Failed';
            Database.update(scope, false);
            failed += scope.size();
        }
    }

    global void finish(Database.BatchableContext bc) {
        System.debug(LoggingLevel.INFO,
            'Reconcile batch complete. processed=' + processed + ' failed=' + failed);
    }
}
