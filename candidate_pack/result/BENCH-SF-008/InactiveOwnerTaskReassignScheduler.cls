/**
 * Schedule with:
 *   System.schedule('Reassign Inactive Tasks Hourly',
 *                   '0 0 * * * ?',
 *                   new InactiveOwnerTaskReassignScheduler());
 *
 * Or run on demand:
 *   Database.executeBatch(new InactiveOwnerTaskReassignBatch(queueId), 200);
 */
global with sharing class InactiveOwnerTaskReassignScheduler implements Schedulable {
    global void execute(SchedulableContext sc) {
        Database.executeBatch(new InactiveOwnerTaskReassignBatch(), 200);
    }
}
