@isTest
private class TaskReassignBatchTest {
    @isTest
    static void testBatchExecution() {
        // Mixed DML 회피를 위해 Setup 객체와 Non-Setup 객체 분리 생성
        Profile p = [SELECT Id FROM Profile WHERE Name='Standard User']; 
        User testUser = new User(Alias = 'inact', Email='inactive123@test.com', 
            EmailEncodingKey='UTF-8', LastName='Testing', LanguageLocaleKey='en_US', 
            LocaleSidKey='en_US', ProfileId = p.Id, 
            TimeZoneSidKey='America/Los_Angeles', UserName='inactive123@test.com.xyz');
        insert testUser;
        
        Group targetQueue = new Group(Name='Test Queue', Type='Queue', DeveloperName='Unassigned_Tasks');
        insert targetQueue;
        
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert new QueueSobject(QueueId = targetQueue.Id, SobjectType = 'Task');
        }
        
        Task t = new Task(Subject='Test', OwnerId=testUser.Id, Status='Not Started');
        insert t;
        
        // 유저 비활성화 (System.runAs로 Mixed DML 에러 우회)
        System.runAs(new User(Id = UserInfo.getUserId())) {
            testUser.IsActive = false;
            update testUser;
        }
        
        Test.startTest();
        Database.executeBatch(new TaskReassignBatch(targetQueue.Id));
        Test.stopTest();
        
        Task updatedTask = [SELECT OwnerId FROM Task WHERE Id = :t.Id];
        System.assertEquals(targetQueue.Id, updatedTask.OwnerId, 'Owner should be reassigned to Queue');
    }
}
