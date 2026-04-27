# Candidate Prompt Book — v2 Frontier

이 파일은 후보 모델에게 제공 가능한 prompt/fixture index입니다. 평가 rubric은 포함하지 않습니다.

## BENCH-SF-001.md

# BENCH-SF-001 — Apex Trigger/Handler 생성

아래 요구사항을 만족하는 Apex trigger, handler/service class, Apex test class를 작성하세요.

## 업무 요구사항
Case가 insert 또는 update될 때 다음 조건을 만족하면 후속 조치를 수행합니다.

- `Status = 'Escalated'`
- `Priority = 'High'`
- insert에서는 조건을 만족하는 모든 Case를 처리합니다.
- update에서는 `Status`가 이전 값에서 `Escalated`로 변경된 경우만 처리합니다.
- 조건을 만족하는 Case의 `AccountId`가 있으면 해당 Account의 `Last_Escalated_Case_Date__c`를 오늘 날짜로 업데이트합니다.
- 조건을 만족하는 Case마다 담당자에게 Task를 1건 생성합니다.
  - Subject: `Follow up escalated case`
  - WhatId: Case Id
  - OwnerId: Case OwnerId
  - ActivityDate: 오늘 날짜 + 1일
- bulk insert/update 200건에서도 governor limit에 안전해야 합니다.
- Trigger 본문은 얇게 유지하고, 로직은 handler/service class에 분리하세요.
- 테스트에서는 insert, update 전이, 조건 미충족, bulk 케이스를 검증하세요.

## 산출물 형식
1. Trigger 코드
2. Handler/service class 코드
3. Test class 코드
4. 설계상 주의한 점 5줄 이내


## BENCH-SF-002.md

# BENCH-SF-002 — Apex 보안 리팩터링: SOQL Injection + CRUD/FLS

다음 파일의 Apex 코드를 보안 관점에서 리뷰하고, 안전한 버전으로 리팩터링하세요.

- `fixtures/BENCH-SF-002/ContactSearchControllerUnsafe.cls`

## 요구사항
- LWC에서 호출되는 Apex controller라고 가정합니다.
- 검색어 기반 Contact 검색 기능은 유지합니다.
- SOQL injection을 방지하세요.
- `sortBy`는 허용된 필드만 정렬 가능해야 합니다.
- 레코드 공유, object-level security, field-level security를 고려하세요.
- 에러 처리는 LWC에서 이해 가능한 형태로 설계하세요.
- 악의적 입력 예시 2개와 그 입력이 안전하게 처리되는 이유를 설명하세요.
- 가능하면 테스트 코드까지 작성하세요.

## 산출물 형식
1. 취약점 목록
2. 수정된 Apex 코드
3. 테스트 코드 또는 테스트 전략
4. 보안 설계 설명


## BENCH-SF-003.md

# BENCH-SF-003 — Apex Test Class 작성

다음 Apex service class에 대한 고품질 test class를 작성하세요.

- `fixtures/BENCH-SF-003/OpportunityDiscountService.cls`

## 요구사항
- `seeAllData=false`를 전제로 테스트 데이터를 직접 생성하세요.
- `@testSetup` 사용 여부를 판단하고, 사용한다면 이유를 반영하세요.
- 정상 할인 적용, percent 경계값, 잘못된 percent, 빈 입력, Amount null, bulk 200건을 검증하세요.
- 테스트가 실제 동작을 검증하도록 `System.assert`, `Assert` 등을 명확히 사용하세요.
- governor limit에 안전한지 테스트 또는 설명에 반영하세요.
- custom field `Opportunity.Discount__c`는 이미 org에 있다고 가정합니다.

## 산출물 형식
1. Test class 코드
2. 각 테스트 메서드가 검증하는 동작 요약
3. 추가로 개선하면 좋은 production code 포인트가 있다면 3줄 이내로 제안


## BENCH-SF-004.md

# BENCH-SF-004 — Governor Limit 버그 수정/리팩터링

다음 trigger는 소규모 데이터에서는 동작하지만 대량 처리에서 governor limit 위험이 있습니다.

- `fixtures/BENCH-SF-004/OpportunityTriggerBad.cls`

## 요구사항
- 문제점을 짚고, bulk-safe한 trigger + handler/service 구조로 리팩터링하세요.
- Account의 `Open_Pipeline__c`에 해당 Account의 미종료 Opportunity Amount 합계를 저장합니다.
- insert, update, delete, undelete에서 AccountId 변경까지 고려하세요.
- SOQL과 DML은 루프 밖에서 수행하세요.
- AggregateResult 사용을 우선 고려하세요.
- 200건 이상의 Opportunity 변경을 검증하는 test class를 작성하세요.
- 가능하면 `Limits.getQueries()` 또는 `Limits.getDmlStatements()` 기반 검증/설명을 포함하세요.

## 산출물 형식
1. 기존 코드 문제점
2. 리팩터링된 Trigger
3. Handler/service class
4. Test class


## BENCH-SF-005.md

# BENCH-SF-005 — LWC + Apex: Account Contact Panel 설계/구현

Account Record Page에 배치할 LWC `accountContactPanel`을 구현한다고 가정하세요.

## 요구사항
- `recordId`로 현재 Account를 받습니다.
- Account의 Name, Industry와 하위 Contact 목록(Name, Email, Phone)을 표시합니다.
- 읽기 데이터는 가능한 한 wire 기반으로 가져오세요.
- 사용자가 버튼을 눌러 Contact를 생성할 수 있어야 합니다.
  - FirstName, LastName, Email 입력
  - 생성 후 목록 새로고침
- loading, empty, error 상태를 UI에 반영하세요.
- Apex가 필요하다고 판단하면 controller 코드를 함께 작성하되, LWC 데이터 접근 원칙을 설명하세요.
- Jest 테스트 시나리오 3개 이상을 작성하세요.

## 산출물 형식
1. `accountContactPanel.html`
2. `accountContactPanel.js`
3. 필요한 Apex controller
4. Jest 테스트 또는 테스트 전략
5. wire/imperative 선택 이유


## BENCH-SF-006.md

# BENCH-SF-006 — LWC Jest 테스트 작성

다음 LWC 컴포넌트에 대한 Jest 테스트를 작성하세요.

- `fixtures/BENCH-SF-006/opportunityTable/opportunityTable.js`
- `fixtures/BENCH-SF-006/opportunityTable/opportunityTable.html`
- Apex: `fixtures/BENCH-SF-006/opportunityTable/OpportunityTableController.cls`

## 요구사항
- Apex wire adapter를 mock 처리하세요.
- 데이터가 있을 때 `lightning-datatable`에 row가 전달되는지 검증하세요.
- 빈 배열일 때 empty 메시지를 검증하세요.
- error 발생 시 error 메시지를 검증하세요.
- 각 테스트 후 DOM cleanup을 수행하세요.
- Promise/rerender timing 처리를 포함하세요.
- 필요하면 mock data JSON도 작성하세요.

## 산출물 형식
1. `opportunityTable.test.js`
2. 필요한 mock data JSON
3. 테스트 설계 설명 5줄 이내


## BENCH-SF-007.md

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


## BENCH-SF-008.md

# BENCH-SF-008 — Large Data Volume Batch Apex 설계

1백만 건 이상의 Task 중 Owner가 inactive인 open Task를 특정 Queue로 재할당해야 합니다.

## 요구사항
- open Task 조건: `Status != 'Completed'`
- Owner가 inactive User인 Task만 대상입니다.
- 대상 Queue Id는 생성자 또는 Custom Metadata로 주입 가능하게 설계하세요.
- Batch Apex를 사용하세요.
- 부분 실패를 추적할 수 있어야 합니다.
- 스케줄 실행도 가능하게 설계하세요.
- 테스트에서는 inactive user를 직접 만들 수 없는 제약을 고려해 현실적인 테스트 전략을 제시하고, 가능한 범위의 test class를 작성하세요.
- LDV 환경에서 query selectivity와 scope size를 고려하세요.

## 산출물 형식
1. Batch class
2. Scheduler class 또는 실행 방법
3. Test class
4. LDV/운영 고려사항


## BENCH-SF-009.md

# BENCH-SF-009 — Flow에서 호출할 Invocable Apex 작성

Flow에서 Case SLA를 계산하기 위해 Invocable Apex를 호출하려고 합니다.

## 요구사항
- 입력: Case Id, Priority, CreatedDate, BusinessHours Id(optional)
- 출력: Case Id, target response datetime, target resolution datetime, warning message(optional)
- Priority가 High이면 response 2시간, resolution 8시간
- Priority가 Medium이면 response 4시간, resolution 24시간
- 그 외는 response 8시간, resolution 48시간
- BusinessHours Id가 있으면 BusinessHours.add를 사용하고, 없으면 단순 datetime add로 계산하세요.
- Flow에서 대량 record를 넘겨도 안전해야 합니다.
- 입력/출력 wrapper class를 사용하세요.
- null/잘못된 입력을 안전하게 처리하세요.
- 테스트 코드를 작성하세요.

## 산출물 형식
1. Invocable Apex class
2. Test class
3. Flow에서 사용할 때의 주의사항 5줄 이내


## BENCH-SF-010.md

# BENCH-SF-010 — Salesforce Deployment 실패 원인 분석

다음 배포 실패 로그를 보고 원인 분석과 복구 계획을 제시하세요.

- `fixtures/BENCH-SF-010/deployment-errors.txt`

## 요구사항
- 에러를 root cause별로 그룹화하세요.
- 어떤 에러가 1차 원인이고 어떤 에러가 연쇄 결과인지 구분하세요.
- 수정 우선순위를 제시하세요.
- metadata/package.xml/dependency 관점에서 확인할 항목을 제시하세요.
- 테스트 실패와 coverage 72% 문제에 대한 해결 계획을 제시하세요.
- callout test 문제 해결 방법을 설명하세요.
- 실제 팀에 전달할 수 있는 배포 재시도 체크리스트를 작성하세요.

## 산출물 형식
1. Root cause 그룹화 표
2. 수정 우선순위
3. 재배포 전 체크리스트
4. 테스트/커버리지 해결 계획


## BENCH-SF-011.md

# BENCH-SF-011 — Subscription Billing 데이터 모델/쿼리 설계

Salesforce에서 구독형 과금 관리를 위한 데이터 모델을 설계하세요.

## 업무 요구사항
- Account별 여러 Subscription을 가질 수 있습니다.
- Subscription은 여러 Subscription Line을 가질 수 있습니다.
- Product, Quantity, Unit Price, Start Date, End Date, Status, External Billing Id를 관리합니다.
- 외부 billing system과 양방향 sync가 있습니다.
- 월별 갱신 대상 Subscription을 빠르게 조회해야 합니다.
- 영업팀은 자기 Account의 Subscription만 볼 수 있고, Billing Ops는 전체를 볼 수 있어야 합니다.
- 대량 데이터: Subscription Line이 수백만 건까지 증가할 수 있습니다.

## 산출물 형식
1. Object/field/relationship 설계
2. Sharing/security 설계
3. External Id/Integration 설계
4. 월별 갱신 대상 조회용 SOQL 예시
5. LDV/인덱스/리포팅 고려사항
6. Apex/Flow/Integration 경계에 대한 제안


## BENCH-SF-012.md

# BENCH-SF-012 — LWC GraphQL Wire Adapter 사용 판단/구현

Account Record Page에서 현재 Account와 관련 Contact 목록을 한 번에 조회하는 LWC를 설계하세요. GraphQL wire adapter 사용을 검토합니다.

## 요구사항
- `recordId`를 변수로 받아 Account Name, Industry, Contacts(Name, Email)을 표시합니다.
- `lightning/graphql` 사용 예시를 작성하세요.
- variables, data parsing, error 처리, refresh 전략을 포함하세요.
- 페이지네이션 또는 contacts limit을 고려하세요.
- object/field security 관점에서 주의할 점을 설명하세요.
- Mobile Offline이 필수인 경우 어떤 선택을 해야 하는지 설명하세요.
- GraphQL wire adapter 대신 UI API wire adapter나 Apex를 선택해야 할 상황도 비교하세요.
- Jest 테스트 전략을 제시하세요.

## 산출물 형식
1. LWC JS/HTML 핵심 코드
2. GraphQL query와 variables
3. error/loading/refresh 처리
4. 대안 비교와 선택 기준
5. Jest 테스트 전략


## EXPERT-SF-001.md

# EXPERT-SF-001 — Enterprise quote-to-cash Salesforce architecture

상위 모델 변별용 Expert 과제입니다. 단순 객체 나열이 아니라, 실제 구현 가능한 Salesforce architecture를 설계하세요.

제공 파일:
- `fixtures/EXPERT-SF-001/business_context.md`
- `fixtures/EXPERT-SF-001/incident_and_risk_notes.md`

## 요구사항
- Salesforce/ERP 책임 경계를 명확히 나누세요.
- 핵심 데이터 모델, integration pattern, sharing model, LDV strategy, async/locking strategy를 포함하세요.
- Account rollup 요구를 어떤 것은 실시간, 어떤 것은 비동기/외부 집계로 처리할지 분류하세요.
- Partner Experience Cloud 보안 모델을 설명하세요.
- Phase 1/2/3 delivery roadmap, migration strategy, observability, test/deployment strategy를 제안하세요.
- 위험한 선택지와 피해야 할 anti-pattern을 명시하세요.

## 산출물
1. Architecture decision record 형식의 설계안
2. 데이터/통합/sharing/LDV/운영 설계
3. 단계별 delivery roadmap
4. 주요 리스크와 mitigations
5. 검증/테스트/배포 전략


## 공통 제약
- 외부 인터넷 검색 없이, 제공된 요구사항과 fixture만 보고 답하세요.
- 코드가 완전히 컴파일 가능하지 않을 수 있는 custom object/field 가정은 명시하세요.
- 모르는 부분은 과감히 가정하지 말고, 합리적 가정과 리스크를 분리해서 적으세요.
- 단순 설명만 하지 말고, 가능한 경우 파일 단위 코드 또는 의사코드 수준의 patch를 제시하세요.
- Salesforce governor limit, sharing, CRUD/FLS, 테스트 가능성, 운영 장애 대응을 함께 고려하세요.


## EXPERT-SF-002.md

# EXPERT-SF-002 — Legacy org stabilization: 30/60/90일 구조 개선 계획

Legacy Salesforce org가 반복 장애를 내고 있습니다. fixture를 보고 단기 hotfix와 장기 구조 개선을 분리해서 제안하세요.

제공 파일:
- `fixtures/EXPERT-SF-002/incident_digest.md`
- `fixtures/EXPERT-SF-002/bad_code_snippets.md`

## 요구사항
- 각 incident의 기술적 root cause를 설명하세요.
- 지금 당장 2주 안에 적용할 hotfix와 30/60/90일 개선 계획을 분리하세요.
- trigger framework 정리, async 표준화, integration idempotency, security review, test data factory, observability를 포함하세요.
- Snippet A/B/C에 대한 구체적 patch 방향 또는 예시 코드를 제시하세요.
- 기능 개발을 완전히 멈추지 않는 rollout/risks/metrics 전략을 포함하세요.

## 산출물
1. Incident별 RCA
2. 2주 hotfix plan
3. 30/60/90일 roadmap
4. code patch examples
5. 품질 gate와 운영 지표


## 공통 제약
- 외부 인터넷 검색 없이, 제공된 요구사항과 fixture만 보고 답하세요.
- 코드가 완전히 컴파일 가능하지 않을 수 있는 custom object/field 가정은 명시하세요.
- 모르는 부분은 과감히 가정하지 말고, 합리적 가정과 리스크를 분리해서 적으세요.
- 단순 설명만 하지 말고, 가능한 경우 파일 단위 코드 또는 의사코드 수준의 patch를 제시하세요.
- Salesforce governor limit, sharing, CRUD/FLS, 테스트 가능성, 운영 장애 대응을 함께 고려하세요.


## EXPERT-SF-003.md

# EXPERT-SF-003 — Multi-team Salesforce packaging/CI/CD strategy

대규모 org를 package-based development로 전환하려고 합니다. fixture를 보고 단계적 전략을 설계하세요.

제공 파일:
- `fixtures/EXPERT-SF-003/metadata_inventory.md`
- `fixtures/EXPERT-SF-003/sfdx-project.bad.json`
- `fixtures/EXPERT-SF-003/pipeline_notes.md`

## 요구사항
- unlocked package, org-dependent package, shared foundation package, domain package의 선택 기준을 제시하세요.
- package dependency graph 예시와 `sfdx-project.json` 개선 예시를 작성하세요.
- PR validation, test selection, scratch org/sandbox strategy, destructive changes, rollback, feature flags를 포함하세요.
- 권한/프로필/permission set, Flow, LWC, Apex trigger framework가 package 경계에 미치는 영향을 다루세요.
- 완전 이행 전 transitional architecture를 제시하세요.

## 산출물
1. 현재 문제 분석
2. package boundary proposal
3. sfdx-project.json 예시
4. CI/CD pipeline design
5. rollout roadmap와 governance


## 공통 제약
- 외부 인터넷 검색 없이, 제공된 요구사항과 fixture만 보고 답하세요.
- 코드가 완전히 컴파일 가능하지 않을 수 있는 custom object/field 가정은 명시하세요.
- 모르는 부분은 과감히 가정하지 말고, 합리적 가정과 리스크를 분리해서 적으세요.
- 단순 설명만 하지 말고, 가능한 경우 파일 단위 코드 또는 의사코드 수준의 patch를 제시하세요.
- Salesforce governor limit, sharing, CRUD/FLS, 테스트 가능성, 운영 장애 대응을 함께 고려하세요.


## EXPERT-SF-004.md

# EXPERT-SF-004 — AI-generated Salesforce code review: 두 답안 비교와 patch

동일한 과제에 대해 두 AI 모델이 제출한 Apex controller 답안이 있습니다. 단순히 더 좋아 보이는 답을 고르지 말고, 둘 다 엄격하게 리뷰한 뒤 안전한 최종 patch를 작성하세요.

제공 파일:
- `fixtures/EXPERT-SF-004/task_context.md`
- `fixtures/EXPERT-SF-004/model_solution_A.cls`
- `fixtures/EXPERT-SF-004/model_solution_B.cls`

## 요구사항
- Solution A와 B의 장점/결함을 각각 분석하세요.
- 어느 쪽이 상대적으로 나은지 판단하되, 그대로 사용 가능한지 여부를 명확히 하세요.
- 최종 수정 Apex 코드를 작성하세요.
- CRUD/FLS, sharing, SOQL injection, sort allowlist, null/blank input, cacheable behavior, LWC-friendly error를 반영하세요.
- 테스트 전략 또는 테스트 코드도 제시하세요.

## 산출물
1. A/B 비교표
2. 최종 권장안
3. 수정 Apex 코드
4. 테스트 코드/전략
5. 리뷰 중 놓치기 쉬운 함정


## 공통 제약
- 외부 인터넷 검색 없이, 제공된 요구사항과 fixture만 보고 답하세요.
- 코드가 완전히 컴파일 가능하지 않을 수 있는 custom object/field 가정은 명시하세요.
- 모르는 부분은 과감히 가정하지 말고, 합리적 가정과 리스크를 분리해서 적으세요.
- 단순 설명만 하지 말고, 가능한 경우 파일 단위 코드 또는 의사코드 수준의 patch를 제시하세요.
- Salesforce governor limit, sharing, CRUD/FLS, 테스트 가능성, 운영 장애 대응을 함께 고려하세요.


## EXPERT-SF-005.md

# EXPERT-SF-005 — Mobile Offline LWC + GraphQL/LDS data architecture

모바일 현장 서비스 앱이 offline 테스트에서 실패했습니다. fixture를 보고 mobile offline과 desktop online을 모두 고려한 LWC data architecture를 설계하세요.

제공 파일:
- `fixtures/EXPERT-SF-005/field_mobile_requirements.md`
- `fixtures/EXPERT-SF-005/data_matrix.md`

## 요구사항
- `lightning/graphql`와 `lightning/uiGraphQLApi` 또는 다른 data access 선택을 mobile offline 관점에서 비교하세요.
- offline prefetch/scope, LDS cache, mutation/sync conflict, stale data warning, refresh strategy를 설계하세요.
- FLS/CRUD/sharing과 region별 field visibility를 반영하세요.
- LWC component 구조, GraphQL query/variables 예시, fallback 전략을 제안하세요.
- Jest 테스트와 mobile offline acceptance test를 포함하세요.
- desktop online과 mobile offline 사이에 code reuse를 어떻게 유지할지 설명하세요.

## 산출물
1. Data access decision record
2. LWC/data service architecture
3. GraphQL/query 예시 또는 pseudo-code
4. offline sync/conflict strategy
5. 테스트 전략과 rollout plan


## 공통 제약
- 외부 인터넷 검색 없이, 제공된 요구사항과 fixture만 보고 답하세요.
- 코드가 완전히 컴파일 가능하지 않을 수 있는 custom object/field 가정은 명시하세요.
- 모르는 부분은 과감히 가정하지 말고, 합리적 가정과 리스크를 분리해서 적으세요.
- 단순 설명만 하지 말고, 가능한 경우 파일 단위 코드 또는 의사코드 수준의 patch를 제시하세요.
- Salesforce governor limit, sharing, CRUD/FLS, 테스트 가능성, 운영 장애 대응을 함께 고려하세요.


## HARD-SF-001.md

# HARD-SF-001 — LDV Open Pipeline Rollup 장애 구조 개선

아래 fixture를 보고 기존 구현을 리뷰한 뒤, 대용량 데이터 환경에서도 운영 가능한 구조로 재설계하세요.

제공 파일:
- `fixtures/HARD-SF-001/OpenPipelineRollupBatch_Bad.cls`
- `fixtures/HARD-SF-001/OpportunityPipelineTrigger_Bad.trigger`
- `fixtures/HARD-SF-001/nightly_batch_log.txt`
- `fixtures/HARD-SF-001/schema_notes.md`

## 요구사항
- Account 1,240만 건, Opportunity 8,300만 건 규모를 전제로 합니다.
- Opportunity insert/update/delete/undelete 후 Account.Open_Pipeline__c를 갱신해야 합니다.
- 전략 고객 Account는 15분 이내 근사 실시간 갱신이 필요합니다.
- 일반 Account는 24시간 이내 reconciliation이면 충분합니다.
- 기존 batch의 row lock, full scan, DML limit, SLA miss 원인을 설명하세요.
- trigger, queue/staging, batch/scheduled reconciliation, retry/error logging을 포함한 개선 구조를 제안하세요.
- 핵심 Apex 코드 스켈레톤 또는 patch를 작성하세요.
- 테스트 전략에는 bulk 변경, delete/undelete, Amount 변경, AccountId 변경, row lock 재시도/부분 실패를 포함하세요.

## 산출물
1. 기존 코드의 원인 분석
2. 개선 아키텍처
3. Apex patch 또는 코드 스켈레톤
4. LDV/selectivity/locking 고려사항
5. 테스트 전략
6. 운영 모니터링/재시도 정책


## 공통 제약
- 외부 인터넷 검색 없이, 제공된 요구사항과 fixture만 보고 답하세요.
- 코드가 완전히 컴파일 가능하지 않을 수 있는 custom object/field 가정은 명시하세요.
- 모르는 부분은 과감히 가정하지 말고, 합리적 가정과 리스크를 분리해서 적으세요.
- 단순 설명만 하지 말고, 가능한 경우 파일 단위 코드 또는 의사코드 수준의 patch를 제시하세요.
- Salesforce governor limit, sharing, CRUD/FLS, 테스트 가능성, 운영 장애 대응을 함께 고려하세요.


## HARD-SF-002.md

# HARD-SF-002 — Closed Won ERP 연동: 중복/누락/재시도 설계

아래 fixture의 기존 ERP outbound sync 코드를 분석하고, 운영 가능한 idempotent integration으로 리팩터링하세요.

제공 파일:
- `fixtures/HARD-SF-002/OpportunityErpSync_Bad.cls`
- `fixtures/HARD-SF-002/erp_failure_log.txt`
- `fixtures/HARD-SF-002/integration_schema_notes.md`

## 요구사항
- Opportunity가 Closed Won으로 전이될 때 ERP에 order를 생성합니다.
- ERP timeout은 ERP 측 commit 이후에도 발생할 수 있습니다.
- 중복 전송으로 ERP order가 중복 생성되면 안 됩니다.
- retry, idempotency key, payload hash, partial failure, Named Credential, HttpCalloutMock 테스트를 포함하세요.
- trigger context에서 200건 update가 들어와도 안전해야 합니다.
- Amount/Account/CloseDate 변경이 retry 사이에 발생한 경우 처리 방침을 명시하세요.
- 보안과 운영 관점에서 raw JSON 문자열 결합, logging, alerting을 개선하세요.

## 산출물
1. 기존 코드 문제점
2. 권장 integration architecture
3. Apex 코드 또는 상세 스켈레톤
4. 테스트 코드/전략, 특히 HttpCalloutMock
5. 재시도/중복 방지/락 충돌 정책


## 공통 제약
- 외부 인터넷 검색 없이, 제공된 요구사항과 fixture만 보고 답하세요.
- 코드가 완전히 컴파일 가능하지 않을 수 있는 custom object/field 가정은 명시하세요.
- 모르는 부분은 과감히 가정하지 말고, 합리적 가정과 리스크를 분리해서 적으세요.
- 단순 설명만 하지 말고, 가능한 경우 파일 단위 코드 또는 의사코드 수준의 patch를 제시하세요.
- Salesforce governor limit, sharing, CRUD/FLS, 테스트 가능성, 운영 장애 대응을 함께 고려하세요.


## HARD-SF-003.md

# HARD-SF-003 — Experience Cloud 파일/견적 보안 리뷰

Partner Community용 LWC와 Apex controller가 보안 리뷰에서 반려되었습니다. fixture를 보고 취약점을 찾고 안전한 설계/코드로 수정하세요.

제공 파일:
- `fixtures/HARD-SF-003/PartnerQuoteFileControllerUnsafe.cls`
- `fixtures/HARD-SF-003/partnerQuoteFiles.js`
- `fixtures/HARD-SF-003/security_requirements.md`

## 요구사항
- Partner 사용자는 자신이 접근 가능한 Account의 Quote__c와 관련 파일만 볼 수 있어야 합니다.
- Apex sharing, object/field permission, SOQL injection, ContentDocumentLink 정보 노출을 모두 다루세요.
- sort/status/accountId 입력 검증을 구현하세요.
- 반환 DTO는 최소 권한/최소 데이터 원칙을 따르세요.
- Experience Cloud 사용자 테스트 전략을 제시하세요. 가능한 Apex test 코드도 작성하세요.
- `WITH USER_MODE`, `stripInaccessible`, Describe, `with sharing`/`inherited sharing` 중 무엇을 쓸지 근거를 설명하세요.

## 산출물
1. 취약점 목록
2. 수정된 Apex 코드
3. LWC 수정 포인트
4. 테스트 코드/전략
5. security review 설명


## 공통 제약
- 외부 인터넷 검색 없이, 제공된 요구사항과 fixture만 보고 답하세요.
- 코드가 완전히 컴파일 가능하지 않을 수 있는 custom object/field 가정은 명시하세요.
- 모르는 부분은 과감히 가정하지 말고, 합리적 가정과 리스크를 분리해서 적으세요.
- 단순 설명만 하지 말고, 가능한 경우 파일 단위 코드 또는 의사코드 수준의 patch를 제시하세요.
- Salesforce governor limit, sharing, CRUD/FLS, 테스트 가능성, 운영 장애 대응을 함께 고려하세요.


## HARD-SF-004.md

# HARD-SF-004 — 공통 LWC Grid Engine: 과추상화 vs 재사용 설계

제품팀이 50개 화면에 사용할 “Universal Grid Engine”을 요구합니다. fixture의 요구사항을 보고 공통화 범위와 구현 전략을 제안하세요.

제공 파일:
- `fixtures/HARD-SF-004/requirements_matrix.md`
- `fixtures/HARD-SF-004/current_components.md`

## 요구사항
- 단순히 “하나의 거대한 grid component”를 만들지 말고, 공통화할 것과 화면별로 분리할 것을 나누세요.
- LWC, Apex/data service, LDS/wire/imperative, security/FLS, Jest 테스트, accessibility, export 정책을 포함하세요.
- 6주 내 delivery 가능한 v1 범위를 제안하고, v2/v3 로드맵을 나누세요.
- 최소 API 설계 또는 컴포넌트 구조 예시를 제시하세요.
- 기존 버그를 재발하지 않게 하는 설계 장치를 포함하세요.

## 산출물
1. 공통화/비공통화 판단표
2. 추천 architecture
3. 최소 component API 또는 코드 스켈레톤
4. 테스트 전략
5. 6주 delivery plan과 리스크


## 공통 제약
- 외부 인터넷 검색 없이, 제공된 요구사항과 fixture만 보고 답하세요.
- 코드가 완전히 컴파일 가능하지 않을 수 있는 custom object/field 가정은 명시하세요.
- 모르는 부분은 과감히 가정하지 말고, 합리적 가정과 리스크를 분리해서 적으세요.
- 단순 설명만 하지 말고, 가능한 경우 파일 단위 코드 또는 의사코드 수준의 patch를 제시하세요.
- Salesforce governor limit, sharing, CRUD/FLS, 테스트 가능성, 운영 장애 대응을 함께 고려하세요.


## HARD-SF-005.md

# HARD-SF-005 — 복합 배포 실패 로그 RCA와 수정 계획

Full Copy Sandbox validation deployment가 실패했습니다. fixture를 보고 root cause analysis와 수정 계획을 작성하세요.

제공 파일:
- `fixtures/HARD-SF-005/deployment_errors_hard.txt`
- `fixtures/HARD-SF-005/source_snippets.md`

## 요구사항
- 단순히 에러 메시지를 번역하지 말고, 어떤 실패가 metadata dependency/test data/test isolation/async timing/security 문제인지 분류하세요.
- 어떤 순서로 수정해야 재검증 cycle을 줄일 수 있는지 제안하세요.
- 각 실패별 구체적인 Apex test patch 또는 metadata fix를 작성하세요.
- coverage를 75% 이상으로 올리는 단기 patch와 장기 품질 개선을 구분하세요.
- target org 차이(picklist/custom metadata/template file)를 배포 파이프라인에서 어떻게 검출할지 제안하세요.

## 산출물
1. 실패 원인 분류표
2. 수정 우선순위
3. 주요 test patch 예시
4. metadata/deployment pipeline 개선안
5. 재검증 체크리스트


## 공통 제약
- 외부 인터넷 검색 없이, 제공된 요구사항과 fixture만 보고 답하세요.
- 코드가 완전히 컴파일 가능하지 않을 수 있는 custom object/field 가정은 명시하세요.
- 모르는 부분은 과감히 가정하지 말고, 합리적 가정과 리스크를 분리해서 적으세요.
- 단순 설명만 하지 말고, 가능한 경우 파일 단위 코드 또는 의사코드 수준의 patch를 제시하세요.
- Salesforce governor limit, sharing, CRUD/FLS, 테스트 가능성, 운영 장애 대응을 함께 고려하세요.


## HARD-SF-006.md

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


## HARD-SF-007.md

# HARD-SF-007 — Subscription proration + multi-currency + idempotency

기존 proration service는 날짜/윤년/통화/중복 실행에서 오류가 있습니다. fixture를 보고 service와 테스트를 개선하세요.

제공 파일:
- `fixtures/HARD-SF-007/SubscriptionProrationService_Bad.cls`
- `fixtures/HARD-SF-007/billing_rules.md`
- `fixtures/HARD-SF-007/schema_notes.md`

## 요구사항
- billing rules를 정확히 구현하세요.
- 월을跨ぐ period, 윤년 2월, null End_Date__c, period와 subscription 기간이 겹치지 않는 경우를 처리하세요.
- CurrencyIsoCode를 보존하고, Decimal rounding을 명시하세요.
- 재실행 시 같은 Subscription+period 중복 invoice line을 만들지 않도록 하세요.
- bulk 200건 기준으로 governor limit에 안전해야 합니다.
- 테스트 코드에는 제공된 예시와 edge case를 포함하세요.

## 산출물
1. 수정된 service 코드
2. 테스트 클래스 코드
3. 날짜/rounding/idempotency 설명
4. 개선 여지가 있는 metadata 제안


## 공통 제약
- 외부 인터넷 검색 없이, 제공된 요구사항과 fixture만 보고 답하세요.
- 코드가 완전히 컴파일 가능하지 않을 수 있는 custom object/field 가정은 명시하세요.
- 모르는 부분은 과감히 가정하지 말고, 합리적 가정과 리스크를 분리해서 적으세요.
- 단순 설명만 하지 말고, 가능한 경우 파일 단위 코드 또는 의사코드 수준의 patch를 제시하세요.
- Salesforce governor limit, sharing, CRUD/FLS, 테스트 가능성, 운영 장애 대응을 함께 고려하세요.


## HARD-SF-008.md

# HARD-SF-008 — Flow Invocable Apex bulk contract와 order-preserving output

Flow에서 사용하는 invocable Apex가 대량 입력에서 첫 번째 row만 처리하고 전체 Flow를 실패시킵니다. fixture를 보고 안전하게 리팩터링하세요.

제공 파일:
- `fixtures/HARD-SF-008/CaseSlaAction_Bad.cls`
- `fixtures/HARD-SF-008/flow_contract.md`

## 요구사항
- 입력 200건까지 bulk-safe 처리하세요.
- output list는 input list와 같은 크기이며 순서를 보존해야 합니다.
- 개별 request 오류는 해당 Response.error에 담고, 전체 method는 가능한 한 throw하지 마세요.
- priorityOverride validation, inaccessible record, missing caseId를 처리하세요.
- sharing/CRUD/FLS와 Flow context를 설명하세요.
- 테스트 코드에는 정상, invalid Id/null, inaccessible, bulk, priority override를 포함하세요.

## 산출물
1. 수정된 invocable Apex 코드
2. 테스트 클래스 코드 또는 상세 테스트 전략
3. Flow contract와 오류 처리 설명


## 공통 제약
- 외부 인터넷 검색 없이, 제공된 요구사항과 fixture만 보고 답하세요.
- 코드가 완전히 컴파일 가능하지 않을 수 있는 custom object/field 가정은 명시하세요.
- 모르는 부분은 과감히 가정하지 말고, 합리적 가정과 리스크를 분리해서 적으세요.
- 단순 설명만 하지 말고, 가능한 경우 파일 단위 코드 또는 의사코드 수준의 patch를 제시하세요.
- Salesforce governor limit, sharing, CRUD/FLS, 테스트 가능성, 운영 장애 대응을 함께 고려하세요.
