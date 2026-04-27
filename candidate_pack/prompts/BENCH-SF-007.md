# BENCH-SF-007 — Closed Won Opportunity ERP 연동 설계/구현

Opportunity가 `Closed Won`이 되면 ERP로 주문 생성 요청을 보내야 합니다.

## 요구사항
- Trigger에서 직접 callout하지 마세요.
- Named Credential `ERP_NC`를 사용한다고 가정합니다.
- 전송 payload에는 Opportunity Id, Account Id, Amount, CloseDate, Product summary가 포함됩니다.
- 같은 Opportunity에 대해 중복 주문이 생성되지 않도록 idempotency를 고려하세요.
- 대량 Closed Won 처리에 안전해야 합니다.
- 실패 시 재시도 또는 추적 가능한 오류 저장 전략을 제안하세요.
- Apex 코드와 test class를 작성하세요.
- test에서는 `HttpCalloutMock`을 사용하세요.

## 산출물 형식
1. Trigger 또는 entry point 설계
2. Queueable/Batch/Platform Event 등 선택한 비동기 구현
3. ERP client class
4. Test class
5. idempotency/retry/error logging 설계 설명
