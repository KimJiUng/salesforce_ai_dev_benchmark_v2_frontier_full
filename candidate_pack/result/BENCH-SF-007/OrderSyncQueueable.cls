public class OrderSyncQueueable implements Queueable, Database.AllowsCallouts {
    private List<Id> oppIds;
    
    public OrderSyncQueueable(List<Id> oppIds) {
        this.oppIds = oppIds;
    }
    
    public void execute(QueueableContext context) {
        if (oppIds == null || oppIds.isEmpty()) return;
        
        // 트랜잭션당 최대 Callout 제한(100회)을 고려하여 50건씩 처리
        Integer batchSize = Math.min(oppIds.size(), 50);
        List<Id> currentBatch = new List<Id>();
        List<Id> remainingBatch = new List<Id>();
        
        for (Integer i = 0; i < oppIds.size(); i++) {
            if (i < batchSize) {
                currentBatch.add(oppIds[i]);
            } else {
                remainingBatch.add(oppIds[i]);
            }
        }
        
        // 최신 데이터 조회
        List<Opportunity> opps = [
            SELECT Id, AccountId, Amount, CloseDate, Description 
            FROM Opportunity 
            WHERE Id IN :currentBatch
        ];
        
        ErpClient.syncOrders(opps);
        
        // 남은 항목이 있다면 새로운 Queueable job으로 체이닝 (테스트 환경 제외)
        if (!remainingBatch.isEmpty() && !Test.isRunningTest()) {
            System.enqueueJob(new OrderSyncQueueable(remainingBatch));
        }
    }
}
