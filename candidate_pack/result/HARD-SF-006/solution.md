# HARD-SF-006 Platform Event 고부하 Consumer 재설계

## 1. 기존 Trigger 문제점
현재 `OrderEventTrigger_Bad`는 Platform Event 트리거 내에서 For 루프를 돌며 직접 HTTP Callout을 수행합니다. 
이는 동기식 Callout 한도(100개)를 초과하며, 5만 건 이상의 피크 발생 시 심각한 병목을 초래합니다. 
또한 단 1건의 실패만 발생해도 `EventBus.RetryableException`이 던져져 최대 2,000건의 이벤트 청크 전체가 무한 재시도(Poison Message 블로킹)되어 시스템 멈춤 상태를 유발할 수 있습니다.

## 2. 개선 Architecture
트리거(Receiver)의 역할과 워커(Processor)의 역할을 분리하여 백압력(Backpressure)을 견디게 합니다.
1. **Event Trigger (Receiver)**: `Order_Event__e`를 수신하면 외부 Callout을 하지 않고, 커스텀 객체인 `Fulfillment_Request__c` (Status = 'Pending') 레코드를 Bulk Insert 합니다. 로컬 DB에 기록하는 것은 Callout 한도 제약을 우회하며 대량 처리에 탁월합니다.
2. **Worker (Processor)**: 비동기 Queueable 또는 Batch Apex가 1분에 한 번씩 스케줄링되어 `Status = 'Pending'`인 `Fulfillment_Request__c`를 조회하고, Callout Limit를 넘지 않게 50~100건 단위로 분할(Chunk)하여 외부 시스템에 Callout 합니다.
3. **멱등성 및 로깅**: 각 Request의 고유 식별자(External Key)를 HTTP Header에 `Idempotency-Key`로 담아 전송하여 중복 생성을 막고, 응답 결과에 따라 로컬 레코드 상태를 'Success' 또는 'Error'로 갱신합니다.

## 3. 테스트 전략 및 운영 모니터링
* **Poison Message 방지 검증**: 개별 실패를 Custom Object의 Status 업데이트로 처리하므로 트리거 전체가 블로킹되는 문제가 없는지 테스트합니다.
* **백압력(Backpressure) 모니터링 전략**: 큐에 대기 중인 `Pending` 상태의 `Fulfillment_Request__c` 레코드 개수를 주기적으로 확인(대시보드 또는 헬스체크 배치)하여, 기준치(예: 5,000건 이상 적체)를 초과하면 시스템 관리자에게 알림(Email/Slack)을 발송하도록 설계합니다.
