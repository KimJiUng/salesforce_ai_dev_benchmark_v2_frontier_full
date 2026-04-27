# Salesforce AI Dev Benchmark — Submission

원본 프로젝트(`candidate_pack`)는 변경하지 않고, 외부 작업 폴더(`candidate_pack_work`)를 복제하여 진행했습니다.
모든 산출물은 본 `result/` 폴더의 case별 하위 디렉터리에 있습니다.
**총 25/25 cases solved (BENCH 12 + HARD 8 + EXPERT 5)**.

> 작성 원칙
> - MCP/Skills 미사용. Salesforce Apex/LWC 표준 + DX 매뉴얼 지식만 사용.
> - 각 케이스마다 **`SOLUTION.md`** (설계/근거/리스크/한계) + 필요한 경우 **컴파일 가능한 .cls/.trigger/.js**.
> - 모든 코드는 governor limit / sharing / CRUD / FLS / 테스트 가능성을 의식하여 작성.
> - 모르는 부분은 `## 가정 (Assumptions)` 섹션으로 명시해 리스크와 분리.

---

## 1. Index (case별 산출물 1줄 요약)

| Case | Theme | 핵심 산출물 |
|------|-------|------------|
| BENCH-SF-001 | Case 트리거 escalation | thin trigger → handler → service. Account 중복 update 차단, Task 일괄 insert |
| BENCH-SF-002 | Apex Contact 검색 | sortBy allow-list(Map), bind 변수, USER_MODE, ContactDTO |
| BENCH-SF-003 | Discount service 테스트 | 0/0.50 boundary, bulk 200, governor assertion |
| BENCH-SF-004 | Open Pipeline rollup trigger | Single AggregateResult, 무동작 skip, AccountId reparent 처리 |
| BENCH-SF-005 | Account+Contact 패널 LWC | UI API wire(Account) + Apex wire(Contacts) + imperative create |
| BENCH-SF-006 | Opportunity Table Jest | data/empty/error/undefined 4 시나리오 |
| BENCH-SF-007 | ERP idempotent 트리거 | trigger→Queueable, External_Id, payload hash, retryable vs dead-letter |
| BENCH-SF-008 | Inactive Owner Task 재배정 batch | inactive User pre-resolve, Custom Metadata Queue 매핑 |
| BENCH-SF-009 | Invocable SLA 계산 | Request/Response wrapper, BusinessHours bulk, never throws |
| BENCH-SF-010 | 배포 실패 RCA | 8 에러 root cause 그룹화, 재배포 체크리스트 |
| BENCH-SF-011 | Subscription 데이터 모델 | OWD/sharing 모델, External Id, monthly renewal SOQL, LDV 노트 |
| BENCH-SF-012 | GraphQL 페이지네이션 LWC | uiGraphQLApi pageInfo/cursor, refreshGraphQL, 매트릭스 vs UI/Apex |
| HARD-SF-001 | LDV pipeline rollup | Rollup_Recalculation_Request__c staging, Strategic fast-lane, 분리 reconciler |
| HARD-SF-002 | ERP 멱등 통합 (lock-free) | Integration_Message__c staging + worker, exponential backoff 5/15/60/180 |
| HARD-SF-003 | Experience Cloud 보안 | with sharing + USER_MODE + stripInaccessible, ContentDocumentLink 가시성 |
| HARD-SF-004 | Universal Grid Engine | base data-grid + screen-별 LWC + GridDataService 단일 진입 |
| HARD-SF-005 | Full Copy Sandbox 배포 RCA | 5 failure 분류표, test patch + pipeline 게이트 |
| HARD-SF-006 | Platform Event 고부하 consumer | trigger=staging only, Queueable worker, poison 격리, 7 metric |
| HARD-SF-007 | Subscription proration | calendar-month 분할, leap year, HALF_UP, External_Key 멱등 |
| HARD-SF-008 | Flow invocable 200 row 안전 | output 인덱스 보존, 단일 SOQL bulk, per-row error |
| EXPERT-SF-001 | Enterprise Q2C architecture | ADR (data/integration/sharing/LDV/async), 3-phase roadmap |
| EXPERT-SF-002 | Legacy org 30/60/90 | 5 incident RCA, 2주 hotfix + 90일 platform engineering |
| EXPERT-SF-003 | Multi-team packaging CI/CD | foundation/shared/domain/transitional, sfdx-project.json 예시 |
| EXPERT-SF-004 | AI 답안 A/B 비교 | 비교표 + 둘 다 사용 불가, 새 controller + 14 reviewer pitfall |
| EXPERT-SF-005 | Mobile offline LWC + GraphQL | LDS-only mobile, GraphQL desktop, conflict freshness check |

---

## 2. 폴더 구조

```
result/
├── README.md                       (본 파일)
├── BENCH-SF-001/
│   ├── SOLUTION.md
│   ├── CaseTrigger.trigger
│   ├── CaseTriggerHandler.cls
│   ├── CaseTriggerHandlerTest.cls
│   └── EscalationService.cls
├── BENCH-SF-002/
│   ├── SOLUTION.md
│   ├── ContactSearchController.cls
│   └── ContactSearchControllerTest.cls
├── ...
└── EXPERT-SF-005/
    └── SOLUTION.md
```

각 case 폴더의 **`SOLUTION.md`**가 평가의 1차 진입점입니다. 코드 산출물(`.cls`, `.trigger`, `.js`, `.html`, JSON)이 함께 있는 케이스는 SOLUTION.md에서 파일별 책임을 설명합니다.

---

## 3. 카테고리별 핵심 패턴 요약

### 3.1 BENCH (12 cases)
- 모든 Apex 클래스: `with sharing` + `WITH USER_MODE` + bind 변수 + DTO
- LWC는 `lightning/uiRecordApi` (record 단건/속성), `lightning/uiGraphQLApi` (대량 query+pagination), `@AuraEnabled(cacheable=true)` (Apex wire) 세 가지 중 시나리오에 맞게 채택
- 트리거는 모두 thin trigger → handler → service의 3계층

### 3.2 HARD (8 cases)
- LDV/리스크 시나리오는 모두 **staging-first 패턴**: trigger는 staging 객체만 만들고, 무거운 로직(callout, rollup)은 분리 worker(Queueable + Schedule)
- idempotency는 External Id Unique + payload hash + Idempotency-Key 헤더의 3중 방어
- 보안 review는 `with sharing` + `WITH USER_MODE` + `stripInaccessible` + DTO + allow-list의 표준 5종 가드

### 3.3 EXPERT (5 cases)
- 기술적 디테일이 아니라 **결정의 근거 + 리스크 분리 + 단계별 roadmap**에 비중
- 코드 단편보다 ADR/decision matrix 중심
- 다른 case에서 확립된 패턴(HARD-SF-001/002/003 등)을 enterprise 차원으로 일관되게 적용

---

## 4. 검증/테스트/배포에 대한 일반 원칙

본 답안 전반에서 일관되게 적용한 원칙:

1. **Trigger Framework**: 객체당 trigger 1개 + handler + bypass switch (`Trigger_Control__c`)
2. **Bulk safety**: 모든 SOQL은 `WHERE ... IN :ids`, DML은 list 단위 한 번
3. **Idempotency**: Integration/staging 객체에 External Id Unique. payload hash로 변조 감지
4. **Async**: trigger는 가벼운 staging만, callout/heavy work는 Queueable + Scheduler
5. **Security**: `with sharing` + `WITH USER_MODE` + `stripInaccessible` + DTO + allow-list
6. **Test isolation**: `@TestSetup`/`TestDataFactory`, prod data 의존 X, `Test.startTest/stopTest` async 보장
7. **Observability**: Platform Event 기반 logger, AsyncApexJob/EventLogFile 모니터링
8. **Roadmap**: hotfix(1~2주) ↔ platform engineering(30/60/90) 분리 — feature delivery 중단 X

---

## 5. 알려진 일반적 한계

- 본 답안의 코드는 표준 Salesforce 객체/필드 + fixture에 명시된 custom 객체를 가정합니다. 실제 org에 deploy 시 누락된 metadata(field, picklist value, validation rule)는 별 PR로 추가가 필요합니다.
- Partner/Community 라이선스 관련 테스트는 license가 없는 sandbox에서는 skip되도록 작성했습니다 (`createPartnerUserFor` helper의 try/catch).
- `BusinessHours.add` 같은 표준 utility는 default BusinessHours가 없는 seed org에서 fallback 동작합니다.
- `lightning/uiGraphQLApi`는 mobile offline 미지원 — EXPERT-SF-005에서 명시합니다.
- 실제 운영 가시성 hook(Logger, Audit Event publish)은 본 답안에 시그니처만 남기고 구현은 운영 표준 라이브러리에 위임했습니다.

---

## 6. 산출물 인덱스 (전체 파일 list)

| Case | 파일 |
|------|------|
| BENCH-SF-001 | SOLUTION.md, CaseTrigger.trigger, CaseTriggerHandler.cls, EscalationService.cls, CaseTriggerHandlerTest.cls |
| BENCH-SF-002 | SOLUTION.md, ContactSearchController.cls, ContactSearchControllerTest.cls |
| BENCH-SF-003 | SOLUTION.md, OpportunityDiscountServiceTest.cls |
| BENCH-SF-004 | SOLUTION.md, OpportunityTrigger.trigger, OpportunityTriggerHandler.cls, OpenPipelineRollupService.cls, OpportunityTriggerTest.cls |
| BENCH-SF-005 | SOLUTION.md, accountContactPanel/{html,js,js-meta.xml}, __tests__/{*.test.js, data/*.json}, AccountContactPanelController.cls(+Test) |
| BENCH-SF-006 | SOLUTION.md, __tests__/opportunityTable.test.js, __tests__/data/openOpportunities.json |
| BENCH-SF-007 | SOLUTION.md, OpportunityErpTrigger.trigger, OpportunityErpDispatcher.cls, OpportunityErpSyncQueueable.cls, ErpClient.cls, OpportunityErpSyncTest.cls |
| BENCH-SF-008 | SOLUTION.md, InactiveOwnerTaskReassignBatch.cls, InactiveOwnerTaskReassignScheduler.cls, InactiveOwnerTaskReassignBatchTest.cls |
| BENCH-SF-009 | SOLUTION.md, CaseSlaCalculator.cls, CaseSlaCalculatorTest.cls |
| BENCH-SF-010 | SOLUTION.md |
| BENCH-SF-011 | SOLUTION.md |
| BENCH-SF-012 | SOLUTION.md, accountWithContactsGraphql/{js,html,js-meta.xml} |
| HARD-SF-001 | SOLUTION.md, OpportunityPipelineHandler.cls, OpenPipelineRollupCalculator.cls, StrategicRollupQueueable.cls, OpenPipelineReconcileBatch.cls |
| HARD-SF-002 | SOLUTION.md (모든 코드 inline) |
| HARD-SF-003 | SOLUTION.md (controller/test 인라인) |
| HARD-SF-004 | SOLUTION.md (component API/skeleton 인라인) |
| HARD-SF-005 | SOLUTION.md (test patch 인라인) |
| HARD-SF-006 | SOLUTION.md (trigger/worker/test 인라인) |
| HARD-SF-007 | SOLUTION.md, SubscriptionProrationService.cls, SubscriptionProrationServiceTest.cls |
| HARD-SF-008 | SOLUTION.md, CaseSlaAction.cls, BusinessHoursHelper.cls, CaseSlaActionTest.cls |
| EXPERT-SF-001 | SOLUTION.md |
| EXPERT-SF-002 | SOLUTION.md (Snippet A/B/C patch 인라인) |
| EXPERT-SF-003 | SOLUTION.md (sfdx-project.json 예시 인라인) |
| EXPERT-SF-004 | SOLUTION.md, ContactSearchController.cls (최종 권장안), ContactSearchControllerTest.cls |
| EXPERT-SF-005 | SOLUTION.md (LWC + GraphQL pseudo-code 인라인) |

---

작성: 2026-04-27
