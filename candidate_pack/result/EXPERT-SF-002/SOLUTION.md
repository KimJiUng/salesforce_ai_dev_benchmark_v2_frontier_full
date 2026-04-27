# EXPERT-SF-002 — Legacy Org Stabilization (30/60/90 Plan)

## 0. 요지

5건의 incident 모두 **공통 root cause = "trigger framework 부재 + async/integration 표준 부재 + sharing/partner 가시성 검증 부재 + test 품질 게이트 부재"**의 4개 도메인에 매핑된다.
`87개 trigger / 24개 @future / no central logging / 71% coverage` 같은 환경 노트가 그 증거.
**개별 증상 fix는 1주 내 hotfix로 멈춤. 2~12주에 걸쳐 plat-engineering 표준화로 재발 방지.**
PM의 신규 기능 요구는 멈추지 않는다 — feature freeze 대신 **bypass switch + parallel platform track**으로 안전하게 동거.

---

## 1. 가정 (Assumptions)

| # | 가정 | 리스크 |
|---|------|--------|
| A1 | 87개 trigger 중 다수는 `static Boolean` recursion guard 사용 (snippet A 패턴) | 일괄 변경 시 의존 흐름 깨짐 — 객체별 단계 마이그레이션 |
| A2 | "production data 의존 test"는 sandbox refresh 시 sample 데이터 잔존에 의존 | full copy refresh 후 즉시 fail |
| A3 | Integration은 Named Credential을 일부 사용하나 idempotency 미구현 | 운영 hotfix로 staging+queueable 패턴 (HARD-SF-002) |
| A4 | Partner Community Plus 라이선스, Quote/Asset에 ContentDocument 노출 사고 | OWD/sharing 모델 점검 필요 |
| A5 | 테스트 환경: scratch + full copy. CI는 jenkins/github actions 가정 | 도구별 세부 명령은 단순화 |

---

## 2. Incident별 RCA

| # | Incident | Severity | Root cause | 카테고리 |
|---|----------|----------|-----------|----------|
| I1 | Bulk import 후 18,000 leads 미할당 | SEV2 | `static Boolean hasRun=true` 가 **batch가 200 row씩 fire되면 첫 batch만 실행**하고 나머지를 스킵 — recursion guard와 reentrancy guard를 혼동 | Trigger framework |
| I2 | Case 생성 p95 9초 | SEV1 | trigger 안에서 row마다 SOQL 2건(Contract+Asset) → 200 batch면 400 SOQL → governor + latency | Bulk pattern |
| I3 | Integration retry 시 work order 중복 | SEV2 | idempotency key 없음, 외부 system이 retry로 중복 처리 | Integration idempotency |
| I4 | Partner가 internal-only quote attachment title 노출 | SEV3 | ContentDocumentLink 노출 시 sharing 평가 누락 (HARD-SF-003 동일) | Security/sharing |
| I5 | Deploy 4일 블록: coverage 71% + prod data 의존 | SEV2 | 신규 클래스 coverage 부족 + test data factory 부재 | Test quality |

### 2.1 I1 더 자세히
- `static Boolean hasRun` 패턴은 "한 transaction 내 trigger 재진입을 막기 위한 guard"이지만:
  - Bulk import (Bulk API/Data Loader)는 **chunk 200 row씩 같은 transaction 외부에서 fire** → 첫 chunk가 끝나면 다음 chunk는 새 transaction이라 다시 fire되어야 함.
  - 그러나 일부 도구(특히 동일 batch context 안)는 같은 transaction 안에서 Trigger.new가 chunk 단위로 fire될 수 있음.
  - 더 결정적인 문제: **현 코드는 모든 lead에 대해 자기 자신을 update**하는 trigger를 작성 — 이 update가 다시 trigger를 fire하지 않도록 하려는 의도였으나, `hasRun=true`로 set한 뒤에 update가 일어나서 자기 자신이 다음 chunk의 가져온 lead까지 막아버림.
- 정답: **recursion guard는 record Id 기반**(`Set<Id> processed` per transaction)이거나, **handler가 idempotent**하도록 작성.

### 2.2 I2 더 자세히
- `for (Case c) { [SELECT ... LIMIT 1] }` × 2 객체 → row count × 2 SOQL. 200 batch면 400 SOQL — governor 한도 내라도 latency가 9s까지 늘어남.
- 정답: **bulk fetch** + `Map<AccountId, Contract>` / `Map<AccountId, Asset>` lookup.

### 2.3 I3 더 자세히
- Outbound HTTP에 `Idempotency-Key` 헤더 없음 + 외부 system이 dedup 못 하면 retry시 중복 work order.
- 정답: HARD-SF-002 패턴 (staging + queueable + idempotency key External Id).

### 2.4 I4 더 자세히
- `ContentDocumentLink WHERE LinkedEntityId IN :quoteIds`만 하면 user가 share받지 않은 파일까지 노출.
- 정답: `WITH USER_MODE` + `with sharing` (HARD-SF-003 패턴).

### 2.5 I5 더 자세히
- Coverage 71% + prod data dependency = `[SELECT ... FROM ContentVersion WHERE Title = 'X' LIMIT 1]` 같은 패턴이 sandbox에서 0건.
- 정답: `@TestSetup`에서 직접 seed + TestDataFactory.

---

## 3. 2주 Hotfix Plan (지금 당장)

> 목표: incident 재발만 차단. 구조 개선은 30/60/90으로 미룸. 모든 패치는 **rollout 가능한 bypass switch** 포함.

| # | 작업 | 산출물 | 소요 |
|---|------|--------|------|
| H1 | I1 — LeadTrigger의 recursion guard를 Set<Id> 기반으로 교체 | LeadTrigger 1 PR + test 추가 | 1d |
| H2 | I2 — CaseTrigger의 SOQL을 bulk lookup으로 교체 | CaseTrigger handler 1 PR | 1d |
| H3 | I3 — sendWorkOrder를 staging+queueable로 임시 wrapping (full HARD-SF-002 마이그레이션은 Phase 2) | Integration_Message__c 객체 + Worker | 3d |
| H4 | I4 — Partner facing Apex/LWC 점검 → `with sharing` + `WITH USER_MODE` (HARD-SF-003 패턴) | 영향 클래스 audit + 핵심 endpoint 1~2개 hotfix | 3d |
| H5 | I5 — coverage 부족 클래스 한정으로 테스트 추가, prod data 의존 테스트는 `@TestSetup` seed로 교체 | TestDataFactory v0 + 핵심 클래스 5개 | 4d |
| H6 | Bypass switch (Custom Setting `Trigger_Control__c.Bypass_Lead__c` 등) 도입 | 모든 hotfix가 bypass 가능하게 | 1d |
| H7 | central logging skeleton (Log__e Platform Event + Logger.cls) | 이후 모든 hotfix에 logging 1줄 추가 | 1d |

> 위 모두 **2주 sprint 1회**에 finishable. 기존 PM features는 trigger 변경 영향이 없는 한 병행 가능.

### 3.1 H1 패치 예 — I1 (Snippet A)
```apex
// Before
public class LeadTriggerGuard { public static Boolean hasRun = false; }
trigger LeadTrigger on Lead (after insert, after update) {
    if (LeadTriggerGuard.hasRun) return;
    LeadTriggerGuard.hasRun = true;
    for (Lead l : Trigger.new) { update new Lead(Id = l.Id, Status = 'Assigned'); }
}

// After (hotfix — 안전한 idempotent)
public class LeadAssignmentService {
    private static Set<Id> processed = new Set<Id>();   // per-transaction
    public static void assign(List<Lead> leads) {
        if (TriggerControl.isBypassed('Lead')) return;
        List<Lead> toUpdate = new List<Lead>();
        for (Lead l : leads) {
            if (processed.contains(l.Id)) continue;     // 같은 transaction 재진입만 막음
            if (l.Status == 'Assigned') continue;       // idempotent: 이미 assigned면 skip
            processed.add(l.Id);
            toUpdate.add(new Lead(Id = l.Id, Status = 'Assigned'));
        }
        if (!toUpdate.isEmpty()) update toUpdate;       // recursion: 새 transaction 진입 시 status='Assigned'라 skip
    }
}
trigger LeadTrigger on Lead (after insert, after update) {
    LeadAssignmentService.assign(Trigger.new);
}
```
- 핵심: `Set<Id> processed`는 **transaction-scope 재진입 가드**. `Status == 'Assigned'` 체크는 **데이터 멱등성**.
- bulk import 18k 건도 chunk 200씩 정상 처리 — 첫 chunk만 막히는 사고가 사라짐.

### 3.2 H2 패치 예 — I2 (Snippet B)
```apex
// Before: row마다 2 SOQL
for (Case c : Trigger.new) {
    Contract con = [SELECT Id FROM Contract WHERE AccountId=:c.AccountId AND Status='Activated' LIMIT 1];
    Asset a    = [SELECT Id FROM Asset    WHERE AccountId=:c.AccountId LIMIT 1];
}

// After: 2 SOQL total
Set<Id> accIds = new Set<Id>();
for (Case c : Trigger.new) if (c.AccountId != null) accIds.add(c.AccountId);

Map<Id, Id> contractByAcc = new Map<Id, Id>();
for (Contract c : [SELECT Id, AccountId FROM Contract
                    WHERE AccountId IN :accIds AND Status='Activated' WITH USER_MODE]) {
    if (!contractByAcc.containsKey(c.AccountId)) contractByAcc.put(c.AccountId, c.Id);
}
Map<Id, Id> assetByAcc = new Map<Id, Id>();
for (Asset a : [SELECT Id, AccountId FROM Asset WHERE AccountId IN :accIds WITH USER_MODE]) {
    if (!assetByAcc.containsKey(a.AccountId)) assetByAcc.put(a.AccountId, a.Id);
}
for (Case c : Trigger.new) {
    Id contractId = contractByAcc.get(c.AccountId);
    Id assetId    = assetByAcc.get(c.AccountId);
    // ... entitlement 결정 로직
}
```
- governor: SOQL 2건 (객체당 1) — bulk 200/2000 모두 동일 비용.
- 동일 Account에 Contract/Asset이 여러 개면 비즈니스 룰에 따라 정렬/ranking 한 결과를 map에 저장.

### 3.3 H3 패치 예 — I3 (Snippet C)
```apex
// Before
@future(callout=true)
public static void sendWorkOrder(Id workOrderId) {
    HttpRequest req = ...;  // no idempotency, no logging
    Http().send(req);
}

// After (hotfix wrapper — 본격 staging은 Phase 2)
public class WorkOrderIntegration {
    public static void enqueue(Id workOrderId) {
        Integration_Message__c m = new Integration_Message__c(
            Topic__c           = 'WorkOrder',
            Idempotency_Key__c = 'WO:' + workOrderId,        // External Id Unique
            Payload__c         = JSON.serialize(buildPayload(workOrderId)),
            Status__c          = 'Pending',
            Attempt__c         = 0,
            Next_Attempt_At__c = System.now()
        );
        try {
            upsert m Integration_Message__c.Idempotency_Key__c;
        } catch (DmlException e) {
            // duplicate idempotency = no-op (이미 큐에 있음)
            Logger.warn('WorkOrder enqueue dup: ' + workOrderId);
        }
        if (!Test.isRunningTest()) System.enqueueJob(new IntegrationWorker());
    }
    // ... buildPayload, 등 ...
}

// 호출부: @future 직접 호출 대신
WorkOrderIntegration.enqueue(workOrderId);
```
- HTTP 호출은 worker가 `Idempotency-Key` 헤더 + retry/backoff로 (HARD-SF-002 참조).
- `Logger`는 H7의 central logging utility.

---

## 4. 30 / 60 / 90 일 Roadmap

### 4.1 30일 — "Trigger framework 표준화 + integration 패턴 통일"

| 항목 | 산출물 |
|------|--------|
| Trigger Framework v1 (단일) | `TriggerHandler` base + dispatcher. 객체별 handler 마이그레이션 (객체 1개씩) |
| Bypass infrastructure | `Trigger_Control__c` Custom Setting (객체별 + 전체 토글) |
| Recursion guard 표준화 | 모든 handler가 `Set<Id> processedIds` 패턴 강제 |
| Integration 패턴 통일 | `Integration_Message__c` 객체 + `IntegrationWorker` Queueable + `IntegrationDispatcherScheduler` (HARD-SF-002 채택) |
| @future → Queueable 마이그레이션 | 24개 중 우선순위 8개 (callout 있는 것부터) |
| Central Logging | `Log__e` Platform Event + `Logger.cls` (debug/info/warn/error). Big Object 보관 7d |
| TestDataFactory v1 | Account/Contact/Lead/Case/Quote 등 핵심 객체 헬퍼 |

### 4.2 60일 — "Async standardization + security review"

| 항목 | 산출물 |
|------|--------|
| 나머지 16개 @future 마이그레이션 | mixed DML / sequence 보장 필요한 것은 Queueable chain으로 |
| Apex Async Job dashboard | AsyncApexJob 상태 + lag 모니터링 |
| Partner Experience Cloud security audit | 모든 controller `with sharing` + `WITH USER_MODE` (HARD-SF-003 패턴) |
| Sharing/CRUD/FLS gate | apex-pmd custom rule로 `without sharing` 또는 inline SOQL injection 패턴 PR fail |
| Test data factory v2 | Subscription/Order/Contract/ContentVersion 헬퍼 추가 |
| Coverage gate | 신규/변경 클래스 80% (org overall 75%). 신규 PR이 80% 미달이면 CI fail |
| Integration replay tooling | Integration_Message__c 운영 콘솔 (LWC) |

### 4.3 90일 — "Quality gate + observability + LDV"

| 항목 | 산출물 |
|------|--------|
| Trigger 통합 완료 | 87개 → 객체당 1개 (예: Lead, Case, Account 등) |
| Logger v2 | severity-based routing (warn → Slack, error → page) |
| Performance budget | 핵심 trigger p95 latency 추적 (<500ms) |
| LDV 위험 객체 sweep | (Account 12M, Subscription, Lead) skinny table/Big Object/Selectivity index 검토 |
| Code health metrics | apex-pmd, sfdx-scanner CI integration. cyclomatic complexity, dead code 보고 |
| Runbook & training | 운영자 인계 문서, on-call rotation, post-mortem template |
| Decommission unmanaged framework | 기존 4개 framework 제거 |

---

## 5. 품질 게이트 (Quality Gates)

### 5.1 PR-time
| 게이트 | 도구 | 기준 |
|--------|------|------|
| Static analysis | apex-pmd, sfdx-scanner | 0 critical |
| Trigger framework conformance | Custom rule | "trigger 본문 1줄(handler 호출) 외 금지" |
| Sharing | Custom rule | `without sharing` 사용 시 reviewer approval label 필수 |
| FLS/USER_MODE | Custom rule | 모든 동적 SOQL은 `Database.queryWithBinds(... USER_MODE)` |
| Coverage | sfdx | changed/new ≥ 80%, overall ≥ 75% |
| Test data | Custom rule | `[SELECT ... FROM ContentVersion]`/`@TestVisible` 없는 prod-dependent SOQL = warn |
| Schema diff | sfdx-git-delta | restricted picklist value/CMD `protected` flag diff = PR comment |

### 5.2 Pre-prod
| 게이트 | 기준 |
|--------|------|
| Validation deploy + RunLocalTests | green |
| Smoke test | 핵심 5 path (Lead 생성, Case 생성, Quote create, integration outbound, partner login) |
| LDV simulation (분기 1회) | bulk 50k import 후 trigger latency p95 |
| Security scan | sfdx-scanner --category Security clean |

### 5.3 Production
| 게이트 | 기준 |
|--------|------|
| Quick deploy 24h 내 | 가능하면 quick deploy |
| Bypass plan | 신규 trigger/integration은 bypass switch 추가 |
| Rollback plan | 문서화 + 자동화 |
| Monitoring | logging dashboard + alert thresholds set |

---

## 6. 운영 지표 (Metrics)

| 도메인 | 지표 | 임계 |
|--------|------|------|
| Trigger latency | p95 ms per trigger | < 500ms |
| Trigger errors | Apex Exception rate | < 0.1% |
| Async | AsyncApexJob queue depth | < 50 |
| Integration | Integration_Message__c.Status='Failed' 24h | < 50 |
| Integration | Integration_Message__c.Status='Poison' 24h | < 5 |
| Partner | login failure 5m | < threshold |
| CI | average PR time-to-validate | < 30min |
| Coverage | overall | ≥ 75% |
| Coverage | changed classes | ≥ 80% |
| Test cycle | green→prod | 1 day median |
| SEV1/2 | per quarter | 감소 추세 |

---

## 7. Rollout / Risk / 기능 개발과 동거

### 7.1 Bypass-first rollout
- 모든 신규 trigger/integration은 **`Trigger_Control__c`의 객체별 토글**로 즉시 disable 가능.
- staging 객체와 worker는 분리되어 enabled toggle만으로 ingestion 정지 가능.
- runbook에 "사고 시 어떤 toggle을 끄는가"를 명시.

### 7.2 Risk register
| 리스크 | 영향 | 완화 |
|--------|------|------|
| Trigger framework 마이그레이션 중 기능 회귀 | SEV2 | 객체별 단계, bypass, regression test, parallel run shadow mode |
| @future → Queueable 변경 시 순서 변경 | SEV3 | Queueable chain or transaction final |
| Logger overhead | latency | platform event sampling/asynchronous publish |
| TestDataFactory에 의존하는 기존 테스트 깨짐 | CI red | 기존 테스트는 그대로, 신규 테스트만 factory 사용 |
| Coverage gate가 features를 막음 | velocity | "변경된 라인 100% 커버" 같은 부분 게이트로 단계 도입 |
| Partner security 강화로 기존 endpoint 깨짐 | UX 회귀 | feature flag + sandbox UAT |

### 7.3 PM features와 동거
- Platform engineering track과 product feature track을 **별 stream**으로 운영.
- PR template에 'platform impact' 체크박스 — feature가 trigger/integration touch하면 platform reviewer required.
- weekly demo로 platform 진척 가시화 → PM이 feature freeze 압력 안 받음.

---

## 8. 산출 매핑

1. **Incident별 RCA** → §2
2. **2주 hotfix plan** → §3
3. **30/60/90 roadmap** → §4
4. **code patch examples** → §3.1, §3.2, §3.3 (Snippet A/B/C)
5. **품질 gate / 운영 지표** → §5, §6
- **rollout / risk / PM 동거** → §7

---

## 9. 알려진 한계

- 87 trigger 일괄 변경의 위험은 단계 마이그레이션으로 줄여도 0이 아님 → SEV1/SEV2 감지 시 즉시 bypass + revert plan.
- Logger의 Platform Event 사용은 Event 한도 소비 — sampling으로 운영. 매우 높은 fire rate trigger는 별도 BigObject 직접 insert.
- `WITH USER_MODE`는 일부 SOQL에서 의도치 않은 0 row를 만들 수 있어 (FLS 차단으로 row 자체가 안 보임), partner-facing 변경 시 sandbox UAT로 실증 필요.
