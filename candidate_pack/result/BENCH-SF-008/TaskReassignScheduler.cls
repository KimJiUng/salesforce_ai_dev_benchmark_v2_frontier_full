public class TaskReassignScheduler implements Schedulable {
    public void execute(SchedulableContext SC) {
        // 스케줄러 실행 시 대상 큐의 Id를 조회
        List<Group> queues = [SELECT Id FROM Group WHERE Type = 'Queue' AND DeveloperName = 'Unassigned_Tasks' LIMIT 1];
        if (!queues.isEmpty()) {
            // LDV 고려하여 Scope Size 설정
            Database.executeBatch(new TaskReassignBatch(queues[0].Id), 200);
        }
    }
}
