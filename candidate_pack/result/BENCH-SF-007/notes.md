# BENCH-SF-007 설계 설명

## 비동기 구현 선택: Queueable
대량의 Closed Won 처리를 위해 Callout 한계(100회)를 넘지 않도록, 50건 단위로 Callout을 수행하고 남은 데이터는 다음 Queueable Job으로 체이닝(`System.enqueueJob`)하는 구조를 선택했습니다. 이는 Batch Apex보다 반응성이 좋고 1회성 트리거 연동에 적합합니다.

## Idempotency (멱등성)
ERP 측에 주문이 중복 생성되는 것을 방지하기 위해, Callout의 HTTP Header에 `Idempotency-Key`로 `Opportunity.Id`를 전달합니다. ERP는 이 Key를 기반으로 이미 생성된 주문이라면 무시하거나 성공 응답을 내려주도록 설계됩니다.

## Error Logging 및 Retry 전략
통신 에러, 500 오류 등이 발생했을 때, Salesforce 시스템에 Exception을 던져 트랜잭션을 롤백하는 대신 실패한 건만 `Error_Log__c` 커스텀 객체에 저장(부분 실패 허용)합니다. 이후 Scheduled Batch 또는 관리자가 UI를 통해 Error Log에 남은 Opportunity를 수집하여 Retry 할 수 있습니다.
