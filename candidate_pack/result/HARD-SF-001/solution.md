# HARD-SF-001 LDV Open Pipeline Rollup 개선 아키텍처

## 1. 기존 코드의 원인 분석
* **Trigger Limit**: `OpportunityPipelineTrigger_Bad`는 모든 DML 이벤트마다 `Database.executeBatch`를 호출합니다. 트랜잭션당 Batch 실행 한도는 매우 낮으며, 대량 데이터 환경에서는 즉시 예외가 발생합니다.
* **Batch Full Scan**: `OpenPipelineRollupBatch_Bad`는 `SELECT Id FROM Account`로 1,240만 건의 Account를 풀 스캔하고, 서브쿼리로 8,300만 건의 기회를 조회하여 CPU Time Limit 및 SOQL Limit 초과와 심각한 성능 저하를 야기합니다.
* **Row Lock**: Account를 무조건 업데이트하므로 여러 Opportunity가 동시에 변경될 때 Account 레코드 락 충돌이 발생합니다.

## 2. 개선 아키텍처
* **Staging Object 패턴**: Trigger에서 직접 Batch를 호출하거나 실시간 집계하지 않고, 변경이 발생한 `AccountId`를 커스텀 객체인 `Rollup_Recalculation_Request__c` (Account 조회, Strategic 여부 복사)에 Insert하여 작업을 큐잉합니다.
* **15분 / Nightly 분리**:
  * 15분 스케줄러: `Strategic__c = true`인 계정의 Request만 모아서 (선택성 높은 쿼리) AggregateResult Batch를 수행합니다.
  * 24시간 야간 스케줄러: `Strategic__c = false`인 일반 계정의 Request를 처리하여 시스템 부하를 분산합니다.
* **Idempotency (중복 제거)**: Batch 쿼리 시 `GROUP BY Account__c`로 중복 요청을 통합하여 Account 1개당 1번만 집계 및 Update가 발생하도록 합니다.

## 3. Apex Patch (스켈레톤)

### 3.1 Trigger 로직 (OpportunityPipelineTrigger.trigger)
```apex
trigger OpportunityPipelineTrigger on Opportunity (after insert, after update, after delete, after undelete) {
    Set<Id> accountIds = new Set<Id>();
    // ... 전이 조건에 맞는 AccountId 수집 로직 (BENCH-SF-004와 동일)
    
    if (!accountIds.isEmpty()) {
        List<Rollup_Recalculation_Request__c> requests = new List<Rollup_Recalculation_Request__c>();
        for (Id accId : accountIds) {
            requests.add(new Rollup_Recalculation_Request__c(Account__c = accId, Status__c = 'Pending'));
        }
        insert requests; // Queueing the work
    }
}
```

### 3.2 LDV Rollup Batch (Strategic 계정용 15분 배치)
```apex
public class StrategicRollupBatch implements Database.Batchable<AggregateResult> {
    public Iterable<AggregateResult> start(Database.BatchableContext BC) {
        // 중복 요청 통합 (Pending 상태인 전략 계정의 AccountId)
        return new AggregateResultIterable([
            SELECT Account__c 
            FROM Rollup_Recalculation_Request__c 
            WHERE Status__c = 'Pending' AND Account__r.Strategic__c = true
            GROUP BY Account__c
        ]);
    }

    public void execute(Database.BatchableContext BC, List<AggregateResult> scope) {
        Set<Id> accIds = new Set<Id>();
        for (AggregateResult ar : scope) { accIds.add((Id)ar.get('Account__c')); }
        
        // Pipeline 재계산
        Map<Id, Account> accUpdates = new Map<Id, Account>();
        for (Id accId : accIds) { accUpdates.put(accId, new Account(Id = accId, Open_Pipeline__c = 0)); }
        
        for (AggregateResult ar : [
            SELECT AccountId, SUM(Amount) total 
            FROM Opportunity 
            WHERE AccountId IN :accIds AND IsClosed = false GROUP BY AccountId
        ]) {
            accUpdates.get((Id)ar.get('AccountId')).Open_Pipeline__c = (Decimal)ar.get('total');
        }
        
        update accUpdates.values();
        
        // 처리 완료된 Request 상태 업데이트
        List<Rollup_Recalculation_Request__c> processed = [
            SELECT Id FROM Rollup_Recalculation_Request__c WHERE Account__c IN :accIds AND Status__c = 'Pending'
        ];
        for (Rollup_Recalculation_Request__c req : processed) { req.Status__c = 'Completed'; }
        update processed;
    }

    public void finish(Database.BatchableContext BC) {}
}
```

## 4. 테스트 전략
1. **Bulk & Isolation**: 200건의 기회를 Insert하고 Staging 객체에 Request가 올바르게 200건(중복된 Account가 있다면 Account 수만큼) 쌓이는지 검증.
2. **Locking & Retry**: 테스트에서 `update` DML시 Lock 충돌 상황을 시뮬레이션 할 수는 없으나, Database.update(false) 옵션을 사용하여 실패한 건에 대해 Request를 'Pending'으로 남겨두고 재시도하는 로직을 추가 검증합니다.
3. **Delete/Undelete**: 기회를 삭제했을 때 Open_Pipeline__c가 차감되고 복구 시 원복되는 전체 파이프라인 전이를 검증합니다.
