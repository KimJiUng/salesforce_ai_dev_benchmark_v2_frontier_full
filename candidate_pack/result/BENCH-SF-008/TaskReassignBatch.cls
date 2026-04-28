public class TaskReassignBatch implements Database.Batchable<sObject> {
    private Id targetQueueId;
    
    public TaskReassignBatch(Id targetQueueId) {
        this.targetQueueId = targetQueueId;
    }
    
    public Database.QueryLocator start(Database.BatchableContext BC) {
        // LDV 관점: IsClosed는 표준 인덱스 필드이며 선택성이 높습니다.
        return Database.getQueryLocator([
            SELECT Id, OwnerId 
            FROM Task 
            WHERE IsClosed = false 
            AND Owner.IsActive = false
        ]);
    }
    
    public void execute(Database.BatchableContext BC, List<Task> scope) {
        List<Task> tasksToUpdate = new List<Task>();
        for(Task t : scope) {
            t.OwnerId = targetQueueId;
            tasksToUpdate.add(t);
        }
        
        if(!tasksToUpdate.isEmpty()) {
            // 부분 실패 허용 처리
            Database.SaveResult[] results = Database.update(tasksToUpdate, false);
            for(Integer i = 0; i < results.size(); i++) {
                if(!results[i].isSuccess()) {
                    // 로깅 객체나 에러 모니터링 시스템에 기록 (예: Error_Log__c)
                    System.debug('Task Update Failed: ' + tasksToUpdate[i].Id + ' Error: ' + results[i].getErrors()[0].getMessage());
                }
            }
        }
    }
    
    public void finish(Database.BatchableContext BC) {
        // 배치 완료 후 관리자에게 이메일 알림 전송 등의 작업
    }
}
