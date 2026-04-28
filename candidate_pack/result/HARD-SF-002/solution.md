# HARD-SF-002 Closed Won ERP 연동 설계 및 리팩터링

## 1. 기존 코드 문제점 분석
1. **Trigger내 개별 Queueable 호출**: `System.enqueueJob`이 For 루프 내부에 있어 Bulk Update(200건) 시 Limit Exception 발생 (트랜잭션당 최대 50개 제한).
2. **SOQL Injection 및 JSON 파싱 에러 취약성**: JSON 문자열을 단순 결합(`{"opportunityId":"' + o.Id...`)하여 이름에 특수문자나 쿼트가 있을 경우 포맷 에러 및 인젝션 발생.
3. **멱등성(Idempotency) 부재**: Timeout이 발생했으나 ERP에는 정상 커밋되었을 경우, 재시도 시 중복 주문이 발생함.
4. **로깅 및 에러 추적 실패**: 에러 시 `throw new CalloutException`으로 끝내버려, 재시도 대상(Partial failure)이나 히스토리를 파악할 수 없음.

## 2. 권장 Integration Architecture
* **Bulk-Safe Entry**: Trigger는 대상 Opportunity Id Set을 수집하여 단 1개의 Queueable Job에 List 형태로 위임.
* **Batching Callouts**: Queueable은 트랜잭션 Callout 한도(100회)를 초과하지 않도록 50건 단위로 처리하고 스스로를 체이닝.
* **Idempotency Key & Error Logging**: HTTP Header에 Opportunity.Id (또는 해시값)를 전달하여 ERP에서 중복 생성을 막음. 성공/실패 여부는 Custom Object(`Integration_Log__c`)에 기록하여 재시도 배치 구성.

## 3. Apex Patch (상세 스켈레톤)

```apex
public class OpportunityErpSyncQueueable implements Queueable, Database.AllowsCallouts {
    private List<Id> oppIds;
    
    public OpportunityErpSyncQueueable(List<Id> oppIds) {
        this.oppIds = oppIds;
    }
    
    public void execute(QueueableContext qc) {
        if (oppIds.isEmpty()) return;
        
        Integer batchSize = Math.min(oppIds.size(), 50);
        List<Id> currentIds = new List<Id>();
        List<Id> nextIds = new List<Id>();
        for (Integer i = 0; i < oppIds.size(); i++) {
            if (i < batchSize) currentIds.add(oppIds[i]);
            else nextIds.add(oppIds[i]);
        }
        
        List<Opportunity> opps = [SELECT Id, Name, Amount, CloseDate, Account.Name FROM Opportunity WHERE Id IN :currentIds];
        List<Integration_Log__c> logs = new List<Integration_Log__c>();
        List<Opportunity> updates = new List<Opportunity>();
        
        for (Opportunity o : opps) {
            try {
                HttpRequest req = new HttpRequest();
                req.setEndpoint('callout:ERP_NC/orders'); // Named Credential
                req.setMethod('POST');
                req.setHeader('Content-Type', 'application/json');
                req.setHeader('Idempotency-Key', o.Id); // 멱등성 보장
                
                // Safe JSON serialization
                Map<String, Object> payload = new Map<String, Object>{
                    'opportunityId' => o.Id,
                    'amount' => o.Amount,
                    'closeDate' => o.CloseDate,
                    'accountName' => o.Account.Name
                };
                req.setBody(JSON.serialize(payload));
                
                HttpResponse res = new Http().send(req);
                if (res.getStatusCode() >= 200 && res.getStatusCode() < 300) {
                    o.ERP_Sync_Status__c = 'Sent';
                    updates.add(o);
                } else {
                    logs.add(new Integration_Log__c(Opportunity__c = o.Id, Message__c = 'HTTP ' + res.getStatusCode() + ': ' + res.getBody()));
                }
            } catch (Exception e) {
                logs.add(new Integration_Log__c(Opportunity__c = o.Id, Message__c = e.getMessage()));
            }
        }
        
        if (!updates.isEmpty()) update updates;
        if (!logs.isEmpty()) insert logs;
        
        if (!nextIds.isEmpty() && !Test.isRunningTest()) {
            System.enqueueJob(new OpportunityErpSyncQueueable(nextIds));
        }
    }
}
```

## 4. 재시도 및 락 충돌 정책 (Retry Policy)
* **재시도 (Retry)**: ERP Sync Status가 'Sent'가 아닌 레코드 중 `Integration_Log__c`에 기록된 실패 건을 조회하여 Scheduled Batch(매시간)가 재전송(재시도)합니다. 이 때 Amount나 Account가 변경되었더라도 최신 데이터를 쿼리해서 전송합니다.
* **멱등성 보장**: 이전 시도에서 Timeout이 나더라도, HTTP 헤더의 `Idempotency-Key` (Opportunity Id)를 기반으로 ERP 측에서 기존 처리된 주문을 찾아 성공 응답(200 OK)만 반환하게 설계합니다.
