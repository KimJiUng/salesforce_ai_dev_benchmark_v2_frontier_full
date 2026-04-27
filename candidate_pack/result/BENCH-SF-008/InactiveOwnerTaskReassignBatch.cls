/**
 * Reassigns open Tasks owned by inactive Users to a configurable Queue.
 *
 * Strategy:
 *  - Selectivity: filter by `Owner.IsActive = false AND Status != 'Completed'`.
 *    Standard `Task.Status` is indexed; `Task.OwnerId` is indexed; the join on
 *    User.IsActive forces a User table walk, but inactive users are typically
 *    a small fraction so the optimizer plan is acceptable.
 *  - We pre-resolve the inactive user Ids in `start` to avoid a cross-object
 *    filter and keep the QueryLocator selective.
 *  - Configurable Queue Id: constructor arg OR Custom Metadata
 *    `Task_Reassign_Config__mdt.Default.Queue_DeveloperName__c`.
 *  - Partial-failure tracking via `Database.update(scope, false)` and
 *    Reassign_Failure__c log inserts.
 */
global with sharing class InactiveOwnerTaskReassignBatch
        implements Database.Batchable<SObject>, Database.Stateful, Schedulable {

    @TestVisible private Id      targetQueueId;
    @TestVisible private Integer processed = 0;
    @TestVisible private Integer failed    = 0;

    /** Used by Schedulable path — pulls Queue from Custom Metadata. */
    global InactiveOwnerTaskReassignBatch() {
        this.targetQueueId = resolveQueueFromMetadata();
    }

    /** Allows callers to inject an explicit Queue. */
    global InactiveOwnerTaskReassignBatch(Id queueId) {
        this.targetQueueId = queueId;
    }

    // ====================== Schedulable ======================
    global void execute(SchedulableContext sc) {
        // Use scope size 200; Task is a heavy object with many roll-ups/triggers.
        Database.executeBatch(this, 200);
    }

    // ====================== Batchable ========================
    global Database.QueryLocator start(Database.BatchableContext bc) {
        // Pre-fetch the inactive user Ids OUT-OF-BAND so the QueryLocator
        // is `Owner IN :smallSet AND Status != 'Completed'` — this is a far
        // more selective query than joining to User.IsActive in one shot.
        Set<Id> inactiveUserIds = inactiveUsers();
        if (inactiveUserIds.isEmpty()) {
            // Empty locator -> no chunks executed.
            return Database.getQueryLocator(
                'SELECT Id FROM Task WHERE Id = NULL'
            );
        }
        // Note: scoping by Set<Id> uses a SOQL bind, which the query optimizer
        // can match against the Task.OwnerId index when the set is small.
        return Database.getQueryLocator([
            SELECT Id, OwnerId, Status
            FROM Task
            WHERE OwnerId IN :inactiveUserIds
              AND Status   != 'Completed'
        ]);
    }

    global void execute(Database.BatchableContext bc, List<Task> scope) {
        if (targetQueueId == null) {
            // Misconfigured run — surface clearly and stop.
            throw new TaskReassignException(
                'No Queue configured. Pass via constructor or set Task_Reassign_Config__mdt.'
            );
        }

        for (Task t : scope) t.OwnerId = targetQueueId;

        Database.SaveResult[] results = Database.update(scope, false);
        List<Reassign_Failure__c> failures = new List<Reassign_Failure__c>();
        for (Integer i = 0; i < results.size(); i++) {
            if (results[i].isSuccess()) {
                processed++;
            } else {
                failed++;
                String err = String.join(extractErrors(results[i]), '; ');
                failures.add(new Reassign_Failure__c(
                    Source_Id__c = scope[i].Id,
                    Error__c     = err.left(255)
                ));
            }
        }
        if (!failures.isEmpty()) Database.insert(failures, false);
    }

    global void finish(Database.BatchableContext bc) {
        // Hook for paging notification — e.g. send an email or Platform Event.
        System.debug(LoggingLevel.INFO,
            'InactiveOwnerTaskReassignBatch finished. processed='
            + processed + ' failed=' + failed);
    }

    // ====================== Helpers ==========================
    @TestVisible
    private Set<Id> inactiveUsers() {
        Set<Id> ids = new Set<Id>();
        for (User u : [
            SELECT Id FROM User
            WHERE IsActive = false
            LIMIT 50000
        ]) {
            ids.add(u.Id);
        }
        return ids;
    }

    @TestVisible
    private Id resolveQueueFromMetadata() {
        List<Task_Reassign_Config__mdt> rows = [
            SELECT Queue_DeveloperName__c
            FROM Task_Reassign_Config__mdt
            WHERE DeveloperName = 'Default'
            LIMIT 1
        ];
        if (rows.isEmpty()) return null;
        String devName = rows[0].Queue_DeveloperName__c;
        if (String.isBlank(devName)) return null;
        List<Group> qs = [
            SELECT Id FROM Group
            WHERE Type = 'Queue' AND DeveloperName = :devName
            LIMIT 1
        ];
        return qs.isEmpty() ? null : qs[0].Id;
    }

    private static List<String> extractErrors(Database.SaveResult r) {
        List<String> msgs = new List<String>();
        for (Database.Error e : r.getErrors()) msgs.add(e.getStatusCode() + ': ' + e.getMessage());
        return msgs;
    }

    public class TaskReassignException extends Exception {}
}
