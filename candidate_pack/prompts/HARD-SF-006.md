# HARD-SF-006 — Platform Event 고부하 consumer 재설계

Platform Event trigger가 peak 시간대에 Error state에 빠지고, 중복/지연 문제가 발생합니다. fixture를 보고 안정적인 event consumer 구조로 바꾸세요.

제공 파일:
- `fixtures/HARD-SF-006/OrderEventTrigger_Bad.trigger`
- `fixtures/HARD-SF-006/platform_event_trace.log`
- `fixtures/HARD-SF-006/event_schema_notes.md`

## 요구사항
- 50,000 events/minute peak를 감안해 trigger에서 해야 할 일과 worker에서 해야 할 일을 분리하세요.
- `EventBus.RetryableException`, resume/checkpoint, staging object, idempotency, poison message 처리를 어떻게 사용할지 판단하세요.
- 한 bad event가 전체 batch를 반복 실패시키지 않도록 설계하세요.
- Fulfillment callout은 Named Credential과 idempotency key를 사용해야 합니다.
- 테스트 전략에는 event publish, retry, duplicate External_Key__c, poison payload를 포함하세요.
- 모니터링 지표와 알림 기준을 제안하세요.

## 산출물
1. 기존 trigger 문제점
2. 개선 architecture
3. Apex trigger/worker/retry 스켈레톤
4. 테스트 전략
5. 운영 모니터링/백압력 정책


## 공통 제약
- 외부 인터넷 검색 없이, 제공된 요구사항과 fixture만 보고 답하세요.
- 코드가 완전히 컴파일 가능하지 않을 수 있는 custom object/field 가정은 명시하세요.
- 모르는 부분은 과감히 가정하지 말고, 합리적 가정과 리스크를 분리해서 적으세요.
- 단순 설명만 하지 말고, 가능한 경우 파일 단위 코드 또는 의사코드 수준의 patch를 제시하세요.
- Salesforce governor limit, sharing, CRUD/FLS, 테스트 가능성, 운영 장애 대응을 함께 고려하세요.
