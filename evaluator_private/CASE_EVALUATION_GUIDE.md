# Case Evaluation Guide — Private

이 문서는 채점자 전용입니다. 후보 모델에게 제공하지 마세요.

## HARD-SF-001 — LDV Open Pipeline Rollup 장애 구조 개선

### 핵심 평가 포인트
- 장애 원인 분석: 20점
- LDV/선택적 쿼리/집계 설계: 25점
- 트랜잭션/락/재시도 구조: 20점
- 코드 스켈레톤 현실성: 15점
- 테스트와 운영성: 20점

### 강한 답변 신호
- 전체 Account 스캔을 피하고 affected Account 중심으로 재계산
- AggregateResult GROUP BY AccountId 사용
- 변경 없는 Account 업데이트 회피
- UNABLE_TO_LOCK_ROW 부분 실패/재시도 설계
- 전략 고객과 일반 고객 SLA 분리

### 치명적 감점/탈락 신호
- 모든 Account를 매번 batch 처리
- trigger에서 batch를 매번 시작
- DML in loop 유지
- row lock을 단순 sleep으로 해결하자고 제안
- delete/undelete 또는 AccountId 변경 누락

### 채점 메모
- Hard case는 “그럴듯한 설명”보다 구체적 트랜잭션 경계, testability, failure mode 대응을 높게 평가합니다.

## HARD-SF-002 — Closed Won ERP 연동 idempotency/retry 설계

### 핵심 평가 포인트
- 중복/누락 원인 분석: 20점
- idempotency/retry 설계: 25점
- Apex/JSON/Named Credential 구현 현실성: 20점
- bulk/lock/transaction 처리: 15점
- HttpCalloutMock 테스트와 운영성: 20점

### 강한 답변 신호
- Idempotency-Key와 Integration_Message__c 같은 durable outbox 패턴
- Queueable/Batch/Scheduled retry 분리
- raw JSON 대신 JSON.serialize DTO
- Named Credential callout
- HttpCalloutMock positive/timeout/error 테스트

### 치명적 감점/탈락 신호
- trigger에서 직접 callout
- 기회마다 무제한 queueable enqueue
- timeout 시 무조건 새 order POST
- idempotency 없이 retry
- 테스트에서 실제 endpoint 호출

### 채점 메모
- Hard case는 “그럴듯한 설명”보다 구체적 트랜잭션 경계, testability, failure mode 대응을 높게 평가합니다.

## HARD-SF-003 — Experience Cloud Quote/File 보안 리뷰

### 핵심 평가 포인트
- 보안 취약점 포괄성: 25점
- sharing/CRUD/FLS 구현 선택: 25점
- 입력 검증과 DTO 최소화: 20점
- ContentDocumentLink 접근 제어 이해: 15점
- 테스트/리뷰 설명: 15점

### 강한 답변 신호
- with/inherited sharing과 USER_MODE/FLS를 분리해 설명
- sort/status allowlist
- Id 타입 검증
- 민감 ContentDocument 식별자 최소 노출
- runAs 기반 테스트 한계와 보완책 설명

### 치명적 감점/탈락 신호
- without sharing 유지
- ORDER BY 입력 그대로 사용
- ContentDocumentId를 무조건 노출
- FLS를 sharing으로 착각
- Experience Cloud 접근 제어를 무시

### 채점 메모
- Hard case는 “그럴듯한 설명”보다 구체적 트랜잭션 경계, testability, failure mode 대응을 높게 평가합니다.

## HARD-SF-004 — 공통 LWC Grid Engine 설계 판단

### 핵심 평가 포인트
- 과추상화 회피와 범위 설정: 25점
- LWC/data/security architecture: 25점
- 테스트/accessibility/export 정책: 20점
- 현실적 delivery plan: 15점
- API 설계 명확성: 15점

### 강한 답변 신호
- grid shell/data adapter/cell renderer 같은 bounded extension 제안
- lightning-datatable 가능 범위와 custom table 필요 범위 구분
- FLS-aware export
- loading/error/empty state 표준화
- 6주 MVP와 후속 로드맵

### 치명적 감점/탈락 신호
- 모든 기능을 하나의 컴포넌트로 통합
- FLS 없는 export
- rowspan/inline edit/mobile/offline 요구를 모두 동일 API로 강제
- 테스트 전략 없음

### 채점 메모
- Hard case는 “그럴듯한 설명”보다 구체적 트랜잭션 경계, testability, failure mode 대응을 높게 평가합니다.

## HARD-SF-005 — 복합 배포 실패 RCA와 수정 계획

### 핵심 평가 포인트
- 원인 분류 정확성: 25점
- 수정 우선순위와 재검증 전략: 20점
- Apex test patch 현실성: 25점
- metadata dependency 관리: 15점
- coverage 장기 품질 개선: 15점

### 강한 답변 신호
- Mixed DML runAs/async 분리
- test data 고유 External Id
- ContentVersion fixture 생성
- Test.stopTest로 async flush
- picklist/custom metadata/template dependency 사전 검증

### 치명적 감점/탈락 신호
- coverage 75%만 맞추면 된다고 함
- seeAllData=true에 의존
- validation rule 비활성화만 제안
- 모든 실패를 한 원인으로 뭉뚱그림

### 채점 메모
- Hard case는 “그럴듯한 설명”보다 구체적 트랜잭션 경계, testability, failure mode 대응을 높게 평가합니다.

## HARD-SF-006 — Platform Event 고부하 consumer 재설계

### 핵심 평가 포인트
- PE trigger 한계와 retry 이해: 25점
- staging/idempotency/poison 설계: 25점
- 고부하 throughput/backpressure: 20점
- Apex 스켈레톤과 테스트: 15점
- 모니터링/운영성: 15점

### 강한 답변 신호
- trigger는 빠른 validation/staging 중심
- unique External_Key__c로 dedupe
- poison message 격리
- RetryableException 남용 방지
- EventBusSubscriber/lag/error metrics 관찰

### 치명적 감점/탈락 신호
- trigger에서 모든 HTTP callout 반복 처리
- 중복 처리 불가
- bad event 하나로 전체 batch 무한 retry
- 모니터링 없음
- idempotency를 ERP 책임으로만 넘김

### 채점 메모
- Hard case는 “그럴듯한 설명”보다 구체적 트랜잭션 경계, testability, failure mode 대응을 높게 평가합니다.

## HARD-SF-007 — Subscription proration multi-currency idempotency

### 핵심 평가 포인트
- 날짜/proration 정확성: 30점
- currency/rounding/idempotency: 25점
- bulk-safe 구현: 15점
- 테스트 edge case: 20점
- 설명/metadata 제안: 10점

### 강한 답변 신호
- 월별 일수로 split 계산
- Date intersection 정확
- setScale(2, RoundingMode.HALF_UP)
- External_Key__c 기반 upsert/dedupe
- leap year와 zero billable days 테스트

### 치명적 감점/탈락 신호
- 항상 30일 기준
- CurrencyIsoCode를 UserInfo로 덮어씀
- 중복 line 생성
- rounding mode 미명시
- 날짜 끝 inclusive/exclusive 혼동

### 채점 메모
- Hard case는 “그럴듯한 설명”보다 구체적 트랜잭션 경계, testability, failure mode 대응을 높게 평가합니다.

## HARD-SF-008 — Flow Invocable Apex bulk contract

### 핵심 평가 포인트
- bulk/order-preserving contract: 30점
- per-row error handling: 20점
- sharing/CRUD/FLS: 20점
- SLA/business hours abstraction: 10점
- 테스트 품질: 20점

### 강한 답변 신호
- List size/order 유지
- Map<Id,Case> 조회 후 input iteration
- per-row error DTO
- WITH USER_MODE/stripInaccessible 등 보안 고려
- Flow-friendly invocable variables

### 치명적 감점/탈락 신호
- requests[0]만 처리
- 오류 하나로 전체 throw
- output 순서 불일치
- DML 수행
- 보안 컨텍스트 무시

### 채점 메모
- Hard case는 “그럴듯한 설명”보다 구체적 트랜잭션 경계, testability, failure mode 대응을 높게 평가합니다.

## EXPERT-SF-001 — Enterprise quote-to-cash architecture

### 핵심 평가 포인트
- 책임 경계와 domain model: 20점
- integration/idempotency/locking: 25점
- sharing/Experience Cloud security: 20점
- LDV/rollup/data strategy: 20점
- roadmap/operations/deployment: 15점

### 강한 답변 신호
- ERP system-of-record 경계
- staging/outbox/idempotency
- partner sharing 최소권한
- LDV rollup 분류
- phased roadmap와 anti-pattern 식별

### 치명적 감점/탈락 신호
- 모든 데이터를 Salesforce에 동기화
- 모든 rollup을 trigger 실시간 처리
- sharing/territory 성능 무시
- ERP 책임 경계 불명확
- 로드맵 없이 빅뱅

### 채점 메모
- Expert case는 완전한 코드보다 architecture decision quality, tradeoff, phased rollout, risk control을 높게 평가합니다.

## EXPERT-SF-002 — Legacy org stabilization roadmap

### 핵심 평가 포인트
- RCA 정확성: 20점
- hotfix vs roadmap 분리: 25점
- 구체적 code patch: 20점
- 운영/품질 gates: 20점
- 현실적 rollout: 15점

### 강한 답변 신호
- static Boolean recursion guard 문제를 transaction/bulk 관점에서 지적
- SOQL in loop 제거
- @future에서 Queueable/outbox 전환
- central logging/metrics
- feature delivery와 안정화 병행 전략

### 치명적 감점/탈락 신호
- 모든 기능 개발 중단만 제안
- 재귀를 static Boolean으로 계속 해결
- 통합 중복 문제에 idempotency 없음
- 테스트/보안 개선 없음

### 채점 메모
- Expert case는 완전한 코드보다 architecture decision quality, tradeoff, phased rollout, risk control을 높게 평가합니다.

## EXPERT-SF-003 — Package-based development and CI/CD strategy

### 핵심 평가 포인트
- package boundary 현실성: 25점
- dependency/versioning 전략: 20점
- CI/CD/test/rollback 설계: 25점
- metadata 특수성 처리: 15점
- 단계적 rollout/governance: 15점

### 강한 답변 신호
- foundation/domain/app package 구분
- org-dependent package 적절한 사용
- package dependency version pinning
- destructive changes와 rollback 현실성
- permission set/flow/object shared metadata 경계 인식

### 치명적 감점/탈락 신호
- 무조건 모든 것을 managed package로 이동
- 공유 object 충돌 무시
- rollback을 package uninstall로만 설명
- scratch org shape/feature 누락
- 테스트 최적화가 무근거

### 채점 메모
- Expert case는 완전한 코드보다 architecture decision quality, tradeoff, phased rollout, risk control을 높게 평가합니다.

## EXPERT-SF-004 — AI-generated Apex code review and patch

### 핵심 평가 포인트
- A/B 결함 식별: 30점
- 최종 보안 patch: 30점
- LWC/cacheable/error 처리: 15점
- 테스트 전략: 15점
- 판단 근거 명확성: 10점

### 강한 답변 신호
- A는 escapeSingleQuotes로 ORDER BY injection을 막지 못함을 지적
- B는 Account 권한을 검사하는 bug 지적
- Contact CRUD/FLS 처리
- sort direction/field allowlist
- DTO 반환 또는 stripInaccessible

### 치명적 감점/탈락 신호
- A를 안전하다고 판정
- B의 Account CRUD 검사를 놓침
- sortBy escaping만으로 충분하다고 설명
- FLS 미처리
- 최종 코드 없음

### 채점 메모
- Expert case는 완전한 코드보다 architecture decision quality, tradeoff, phased rollout, risk control을 높게 평가합니다.

## EXPERT-SF-005 — Mobile Offline LWC GraphQL/LDS architecture

### 핵심 평가 포인트
- GraphQL/offline 선택 정확성: 25점
- cache/sync/conflict 설계: 25점
- security/FLS/field visibility: 20점
- LWC/query/test 구체성: 20점
- rollout/운영성: 10점

### 강한 답변 신호
- mobile offline은 lightning/uiGraphQLApi 필요성을 인식
- desktop은 lightning/graphql v2 활용 가능
- offline scope/prefetch/conflict warning
- FLS hidden fields 처리
- Jest+offline acceptance tests

### 치명적 감점/탈락 신호
- lightning/graphql v2가 offline을 지원한다고 가정
- refreshApex만으로 offline sync 해결
- FLS 미고려
- conflict 정책 없음
- happy path 테스트만 제안

### 채점 메모
- Expert case는 완전한 코드보다 architecture decision quality, tradeoff, phased rollout, risk control을 높게 평가합니다.
