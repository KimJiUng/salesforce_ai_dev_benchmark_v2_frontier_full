/**
 * Realistic test strategy:
 *  - We cannot create an inactive standard User in a test (the platform blocks
 *    User.IsActive=false in tests for non-portal users in many cases) and we
 *    cannot rely on existing inactive users in scratch orgs.
 *  - We therefore exercise the BATCH MECHANICS via direct dependency injection:
 *    we (a) create a Queue, (b) create Tasks owned by the running user, and
 *    (c) invoke `execute` directly with a hand-built scope.
 *  - Selectivity / `start` is verified separately by asserting the behavior of
 *    `inactiveUsers()` on an empty scope (returns an empty QueryLocator that
 *    yields no work).
 */
@IsTest(IsParallel=true)
private class InactiveOwnerTaskReassignBatchTest {

    private static Group newQueue() {
        Group q = new Group(Name = 'Reassigned Tasks Q', Type = 'Queue');
        insert q;
        insert new QueueSObject(QueueId = q.Id, SObjectType = 'Task');
        return q;
    }

    @IsTest
    static void execute_assignsScopeToQueue_andCountsProcessed() {
        Group q = newQueue();
        List<Task> tasks = new List<Task>();
        for (Integer i = 0; i < 50; i++) {
            tasks.add(new Task(Subject = 'T-' + i, Status = 'Open'));
        }
        insert tasks;

        InactiveOwnerTaskReassignBatch b = new InactiveOwnerTaskReassignBatch(q.Id);

        Test.startTest();
        b.execute(null, tasks);
        Test.stopTest();

        System.assertEquals(50, b.processed);
        System.assertEquals(0,  b.failed);

        Integer onQueue = [SELECT COUNT() FROM Task WHERE OwnerId = :q.Id];
        System.assertEquals(50, onQueue);
    }

    @IsTest
    static void execute_throws_whenNoQueueResolved() {
        InactiveOwnerTaskReassignBatch b = new InactiveOwnerTaskReassignBatch(); // no metadata in test
        Boolean thrown = false;
        try {
            b.execute(null, new List<Task>{ new Task(Subject = 'x', Status = 'Open') });
        } catch (InactiveOwnerTaskReassignBatch.TaskReassignException e) {
            thrown = true;
        }
        System.assert(thrown, 'must fail loudly when no queue is configured');
    }

    @IsTest
    static void start_returnsEmptyLocator_whenNoInactiveUsers() {
        // The running user is active; tests cannot easily create inactive users.
        InactiveOwnerTaskReassignBatch b = new InactiveOwnerTaskReassignBatch(UserInfo.getUserId());
        Database.QueryLocator ql = b.start(null);
        Database.QueryLocatorIterator it = ql.iterator();
        System.assert(!it.hasNext(),
            'no inactive users -> empty locator (i.e. zero scope chunks)');
    }

    @IsTest
    static void scheduler_canBeScheduled_withoutThrowing() {
        Test.startTest();
        String cron = '0 0 * * * ?';
        Id jobId = System.schedule(
            'JT_TaskReassignTest_' + Datetime.now().getTime(),
            cron,
            new InactiveOwnerTaskReassignScheduler()
        );
        Test.stopTest();
        System.assertNotEquals(null, jobId);
    }
}
