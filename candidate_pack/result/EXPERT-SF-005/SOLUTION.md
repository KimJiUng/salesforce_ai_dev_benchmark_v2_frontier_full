# EXPERT-SF-005 — Mobile Offline LWC + GraphQL/LDS Data Architecture

## 0. 요지 (TL;DR)

> **모바일 offline = LDS adapter (`getRecord`/`getRecords`/`getRelatedListRecords`) 기반.**
> **데스크톱 online = `lightning/uiGraphQLApi`로 풍부한 필터/조인.**
> 동일 컴포넌트가 두 환경을 모두 지원하려면 **얇은 data service 레이어**(`technicianDataService.js`)에서 환경에 따라 source를 분기. 컴포넌트는 데이터 source를 모르고, 결과 shape만 안다.
> Conflict는 **WorkOrder close 전에 server-side fresh 검증** + **stale-warning UI** 패턴으로 해결.

> 핵심 한 줄: **GraphQL은 mobile offline에서 캐시되지 않는다 → 모바일 화면에서는 GraphQL을 쓰지 마라.** Apex `@AuraEnabled(cacheable=true)`도 동일 — LDS 어댑터(UI API)만 offline에서 동작.

---

## 1. 가정 (Assumptions)

| # | 가정 | 리스크 |
|---|------|--------|
| A1 | "현재 LWC가 lightning/graphql v2를 모든 곳에 사용" → 모바일 Salesforce app에서 offline 시 캐시 없음 → 실패 | offline test가 'Salesforce Mobile App with offline mode'를 의미한다고 가정 |
| A2 | 4,000 user 중 partner 라이선스 일부 포함 가능 | partner는 별도 sharing/permset |
| A3 | Field tech은 Salesforce Mobile App + Field Service mobile (FSL) 두 가지 사용 가능 | FSL 모바일은 별도 offline runtime |
| A4 | GraphQL `lightning/uiGraphQLApi`는 desktop/online에서만 신뢰. mobile offline 캐시 적용 X | Salesforce가 향후 graphql offline cache를 발표하면 재평가 |
| A5 | LDS 어댑터(`getRecord`, `getRecords`, `getRelatedListRecords`, `getPicklistValues`)는 모바일 offline에서 prefetch + cache 가능 | offline records는 디바이스에 SQLite로 저장 |
| A6 | "사용자별 region에 따른 FLS"는 region-permset로 구현 | 데이터 model 자체는 한 객체 |

---

## 2. Data Access Decision Record

### 2.1 옵션 비교

| 옵션 | desktop online | mobile online | mobile offline | 적합 |
|------|---------------|---------------|----------------|------|
| `lightning/uiRecordApi`(LDS) | ✅ 캐시 + reactive | ✅ | ✅ **prefetch 가능** | mobile primary |
| `lightning/uiGraphQLApi`(GraphQL) | ✅ 풍부한 query, pagination | ✅ | ❌ **offline 미지원** | desktop primary |
| `@AuraEnabled(cacheable=true)` Apex | ✅ | ✅ | ❌ **offline 미지원** | filter/aggregate 불가피한 케이스에만 |
| Apex imperative + custom store | ✅ | ✅ | △ 직접 구현 가능하나 복잡 | 마지막 수단 |

### 2.2 결정 (ADR)
- **모바일 화면은 LDS adapter만**: `getRecord`(Account/WorkOrder/Asset/Entitlement), `getRelatedListRecords`(Cases), `getPicklistValues`.
- **desktop의 풍부한 필터/검색**은 `lightning/uiGraphQLApi` (대량 record 쿼리, filter/sort/pagination).
- **mutation**: `updateRecord`/`createRecord`(LDS) 우선. Server-side validation이 복잡하면 Apex 사용 — 단 mobile offline에서는 LDS draftActions가 자동으로 큐잉.
- **inspection note 작성(offline)**: `createRecord(InspectionNote__c, ...)` LDS — offline 시 draftAction queue로 보관, online 복귀 시 자동 sync.

### 2.3 GraphQL은 왜 모바일 offline에서 실패하나
- `lightning/uiGraphQLApi`는 LDS 캐시에 record-level로 저장되지 않음.
- offline 디바이스의 SQLite 캐시는 **표준 record id 기반 스키마** — GraphQL 결과 shape이 임의이라 매핑 불가.
- Salesforce mobile offline 문서: "Use UI API record adapters for offline. GraphQL responses are not cached for offline access."
- 따라서 모바일 offline에서 GraphQL 쿼리는 네트워크 호출이 실패하면 데이터 없음 + 에러.

---

## 3. LWC 아키텍처

```
┌─────────────────────────────────────────────────────┐
│  Page LWC: technicianWorkspace                     │
│  - 같은 props/같은 UI                              │
│  - data source agnostic                            │
└────────────────┬────────────────────────────────────┘
                 │
                 ▼
┌─────────────────────────────────────────────────────┐
│  c-account-summary  c-asset-card                   │
│  c-workorder-detail  c-entitlement-banner          │
│  c-recent-cases  c-inspection-form                 │
│   → 각 컴포넌트는 'data service'에서 데이터 받음     │
└────────────────┬────────────────────────────────────┘
                 │ uses
                 ▼
┌─────────────────────────────────────────────────────┐
│  technicianDataService.js  (얇은 분기)             │
│  - useRecord(id, fields, opts)                      │
│      desktop: GraphQL by Id (rich)                  │
│      mobile : @wire(getRecord, { recordId, fields })│
│  - useRelated(id, relation, fields, opts)           │
│      desktop: GraphQL nested                        │
│      mobile : @wire(getRelatedListRecords, ...)     │
│  - mutate(record)                                   │
│      LDS updateRecord (둘 다)                       │
│  - submitWithFreshGuard(workOrderId)                │
│      online 강제 + entitlement 비교 → conflict 검출 │
└─────────────────────────────────────────────────────┘
                 │
                 ▼
┌─────────────────────────────────────────────────────┐
│  Apex (필요 시)                                    │
│  - WorkOrderCloseService.closeWithFreshness(...)    │
│  - InspectionPrefetchController.scope(...)          │
│  - region-aware DTO (FLS-stripped)                  │
└─────────────────────────────────────────────────────┘
```

### 3.1 환경 분기 방법
```js
// formFactor.js (utility)
import FORM_FACTOR from '@salesforce/client/formFactor';
export const IS_MOBILE = FORM_FACTOR === 'Small' || FORM_FACTOR === 'Medium';
```
- `@salesforce/client/formFactor`로 데스크톱/모바일 구분.
- offline 자체는 어댑터 입장에서는 자동 — `@wire(getRecord)`가 캐시 hit 시 즉시 반환, miss + offline 시 error.
- 'OFFLINE' 상태 자체를 컴포넌트가 알고 싶으면 `navigator.onLine` 또는 platform offline event 구독 (FSL mobile).

### 3.2 컴포넌트 코드 스켈레톤 — `c-workorder-detail`
```js
// workorderDetail.js
import { LightningElement, api, wire } from 'lwc';
import { getRecord, getFieldValue, updateRecord } from 'lightning/uiRecordApi';

import WO_OBJECT  from '@salesforce/schema/WorkOrder';
import WO_STATUS  from '@salesforce/schema/WorkOrder.Status';
import WO_PRIO    from '@salesforce/schema/WorkOrder.Priority';
import WO_ENT_ID  from '@salesforce/schema/WorkOrder.EntitlementId';
import ENT_STATUS from '@salesforce/schema/Entitlement.Status';
import ENT_END    from '@salesforce/schema/Entitlement.EndDate';
import ENT_HOURS  from '@salesforce/schema/Entitlement.Remaining_Hours__c';

const WO_FIELDS = [WO_STATUS, WO_PRIO, WO_ENT_ID];

export default class WorkorderDetail extends LightningElement {
    @api recordId;
    wired;
    entitlementId;
    entitlementWired;

    @wire(getRecord, { recordId: '$recordId', fields: WO_FIELDS })
    wireWO(result) {
        this.wired = result;
        this.entitlementId = result.data ? getFieldValue(result.data, WO_ENT_ID) : null;
    }

    @wire(getRecord, { recordId: '$entitlementId',
                       fields: [ENT_STATUS, ENT_END, ENT_HOURS] })
    wireEnt(result) { this.entitlementWired = result; }

    get woStatus()      { return this.wired.data && getFieldValue(this.wired.data, WO_STATUS); }
    get entitlementOk() { return this.entitlementWired.data &&
                          getFieldValue(this.entitlementWired.data, ENT_STATUS) === 'Active'; }

    async closeWorkOrder() {
        // online 강제 + 서버 fresh 검증
        if (!navigator.onLine) {
            this.toast('Cannot close WorkOrder offline. Reconnect first.');
            return;
        }
        try {
            // server에 fresh entitlement 확인 위임
            const res = await closeWithFreshness({ workOrderId: this.recordId });
            if (res.conflict) {
                this.toast('Entitlement changed. Refresh and try again.', 'warning');
                return;
            }
            // LDS update
            await updateRecord({ fields: { Id: this.recordId, Status: 'Closed' } });
            this.toast('Closed', 'success');
        } catch (e) {
            this.toast('Close failed: ' + (e.body?.message ?? 'Unknown'), 'error');
        }
    }

    toast(msg, variant='info') { /* ShowToastEvent */ }
}
```

### 3.3 `c-inspection-form` (offline create)
```js
import { createRecord } from 'lightning/uiRecordApi';

async save() {
    try {
        // online: 즉시 commit. offline: LDS draft queue에 보관 후 자동 sync
        await createRecord({
            apiName: 'Inspection_Note__c',
            fields: {
                WorkOrder__c: this.workOrderId,
                Notes__c    : this.notes,
                Captured_At__c: new Date().toISOString()
            }
        });
        this.toast('Saved (will sync if offline)');
    } catch (e) {
        this.toast('Save failed: ' + (e.body?.message ?? ''), 'error');
    }
}
```
- LDS는 offline 시 draftAction(저장 큐)에 보관 → online 복귀 시 자동 commit.
- conflict가 발생하면 모바일 standard inbox에 표시(Salesforce mobile app handle).

---

## 4. GraphQL 예시 (desktop only)

`technicianWorkspaceDesktop.js`:
```js
import { LightningElement, api, wire } from 'lwc';
import { gql, graphql } from 'lightning/uiGraphQLApi';

export default class TechnicianWorkspaceDesktop extends LightningElement {
    @api accountId;
    statusFilter = ['New','In Progress'];

    variables = {};
    connectedCallback() {
        this.variables = { acc: this.accountId, statuses: this.statusFilter };
    }

    @wire(graphql, {
        query: gql`
            query Tech($acc: ID, $statuses: [String]) {
              uiapi {
                query {
                  WorkOrder(where: { AccountId: { eq: $acc },
                                     Status:    { in: $statuses } },
                            orderBy: { Priority: { order: ASC } },
                            first: 50) {
                    edges { node {
                      Id
                      CaseNumber: WorkOrderNumber { value }
                      Status     { value }
                      Priority   { value }
                      Entitlement { Status { value } EndDate { value } }
                      Account     { Name { value } Service_Tier__c { value } }
                    } }
                    pageInfo { hasNextPage endCursor }
                  }
                }
              }
            }
        `,
        variables: '$variables'
    })
    handle(result) { this.result = result; }
    get rows() { return this.result?.data?.uiapi?.query?.WorkOrder?.edges ?? []; }
}
```
- desktop만 표현. mobile에서는 `c-technician-workspace-mobile`이 LDS 패턴으로 같은 데이터를 보여줌.

---

## 5. Offline Prefetch / Scope

### 5.1 Salesforce Mobile App Briefcase Builder
- 관리자가 **Briefcase**(rule based scoping)으로 prefetch 정의:
  - "WorkOrder where OwnerId = :CurrentUser AND Status IN ('New','Scheduled') 30일 이내"
  - 이 WorkOrder의 parent Account/Asset/Entitlement/recent Case 자동 prefetch
- LDS adapter는 Briefcase로 prefetch된 record를 자동 hit.

### 5.2 Field Service Mobile (FSL) priming
- FSL mobile은 별 priming 룰: "내 today's appointments + dependent record".
- 본 답안의 LWC는 두 환경 공통 LDS API만 사용하므로 어느 priming이든 동작.

### 5.3 Picklist
- `getPicklistValues`(LDS)는 offline 캐시됨 → 모바일에서 사용해도 안전.

---

## 6. Mutation / Sync / Conflict 전략

### 6.1 conflict 시나리오 (요구사항 직격)
> "Entitlement changed while offline → user must see a sync warning and cannot close WorkOrder until refreshed"

### 6.2 설계
- **WorkOrder close는 always online 강제**: `if (!navigator.onLine) reject`.
- 서버 측에 freshness check Apex:
```apex
public with sharing class WorkOrderCloseService {
    public class CloseResult {
        @AuraEnabled public Boolean conflict;
        @AuraEnabled public String message;
    }
    @AuraEnabled
    public static CloseResult closeWithFreshness(Id workOrderId) {
        WorkOrder wo = [SELECT Id, EntitlementId, Status FROM WorkOrder
                         WHERE Id=:workOrderId WITH USER_MODE LIMIT 1];
        if (wo.EntitlementId == null) return resp(true, 'No entitlement linked');
        Entitlement e = [SELECT Id, Status, EndDate, Remaining_Hours__c
                          FROM Entitlement WHERE Id=:wo.EntitlementId WITH USER_MODE LIMIT 1];
        if (e.Status != 'Active' || e.EndDate < Date.today() || e.Remaining_Hours__c <= 0) {
            return resp(true, 'Entitlement no longer active');
        }
        // 비DML — 실제 close는 LWC가 LDS updateRecord로 수행 (회복적)
        return resp(false, null);
    }
    private static CloseResult resp(Boolean c, String m) {
        CloseResult r = new CloseResult(); r.conflict=c; r.message=m; return r;
    }
}
```
- LWC는 결과를 보고 toast + 화면 새로 fetch (`refreshApex(this.entitlementWired)`).
- LDS는 server fresh data를 자동 가져오므로 한 번 refresh 후 user는 최신 상태로 진행.

### 6.3 Inspection note (offline create) sync
- LDS draft action queue → online 시 자동 sync. 실패 시 모바일 inbox에 conflict notification.
- 서버 측에 dedup가 필요하면 `Inspection_Note__c.External_Key__c = WorkOrderId + ':' + ClientGuid` (External Id Unique) — replay 시 dedup.

### 6.4 stale-data warning UI
- 컴포넌트가 record의 `LastModifiedDate`를 추적. mobile에서 5분 이상 지난 record는 banner ("Data is offline cached, last refreshed at HH:MM").
- online 복귀 시 자동으로 `getRecord` 재발화 + banner 제거.

---

## 7. FLS / CRUD / Sharing / Region

### 7.1 Region별 field visibility
- "billing-only fields"는 field tech의 region permset에서 read=false → LDS가 자동으로 hidden.
- LDS adapter에 hidden field 요청 시 `undefined` 반환 — 컴포넌트는 `getFieldValue(...)`가 undefined인지 분기.
- desktop GraphQL도 동일: 권한 없는 필드는 `null`.

### 7.2 Partner subcontractor
- `Case` 필드 일부만 → permset로 hidden. `c-recent-cases`에서 `getRelatedListRecords`로 가져온 row에 hidden field가 undefined → 그 컬럼만 안 보임.
- desktop의 GraphQL 응답도 마찬가지.

### 7.3 Apex (close service)
- `with sharing` + `WITH USER_MODE`. 사용자가 그 entitlement에 접근 못 하면 `conflict=true, message='Insufficient access'`.

### 7.4 region-aware DTO (선택)
- 향후 advanced UI 분기가 필요하면 `RegionContextController.@AuraEnabled(cacheable=true) loadProfile()` 한 번만 호출하여 사용자 region tag 받기 → 컴포넌트 분기.

---

## 8. Code Reuse 전략 — desktop online ↔ mobile offline

### 8.1 layered 컴포넌트
- **Presentational components** (`c-workorder-card`, `c-account-summary`)는 `@api` props만 받고 데이터 source 모름 → 100% 재사용.
- **Container components**가 환경에 따라 다른 source 사용:
  - `c-workorder-detail` (모바일/공통): LDS
  - `c-workorder-detail-desktop` (데스크톱 풍부 query): GraphQL
- 또는 `technicianDataService.js`가 동일 API로 위장:
```js
// technicianDataService.js (요지)
export function useRecord(recordId, fields) {
    if (IS_MOBILE) return wireGetRecord(recordId, fields);
    return wireGraphqlByRecord(recordId, fields);  // 동일 shape return
}
```
- 요점: data shape를 통일하면 presentational layer 100% reuse, container만 환경별로 분리.

### 8.2 Apex 재사용
- `WorkOrderCloseService.closeWithFreshness`는 환경 상관없이 같은 메서드 — desktop도 동일 호출 가능.

---

## 9. 테스트 전략

### 9.1 Jest (LWC unit)
| 시나리오 | 무엇을 검증 |
|---------|-------------|
| Happy: WorkOrder + Entitlement Active | "Close" 버튼 enabled |
| Entitlement Status='Inactive' | "Close" disabled, banner |
| navigator.onLine=false → Close 시도 | toast "reconnect" + close 호출 안 됨 |
| LDS error (record not accessible) | 빈 상태 + friendly 메시지 |
| Field hidden by FLS | undefined → 그 컬럼 안 보임 |
| Inspection note save online | createRecord 1회 호출 |
| Inspection note save offline (LDS draft) | createRecord 호출 후 toast "will sync" |
| Stale data > 5min | banner 표시 |

### 9.2 Apex 단위 테스트
- `WorkOrderCloseService` happy/conflict/no-entitlement/insufficient-access.

### 9.3 Mobile offline acceptance test
| # | 시나리오 | 기대 |
|---|----------|------|
| MA1 | 디바이스 offline, prefetch된 WorkOrder 화면 진입 | 데이터 표시, banner "offline" |
| MA2 | offline에서 inspection note 작성/저장 | 로컬 저장 성공, 큐에 들어감 (Salesforce inbox 표시) |
| MA3 | online 복귀 | inspection note 자동 sync, conflict 없음 시 무 알림 |
| MA4 | offline 중 server에서 entitlement 변경 | online 복귀 후 close 시도 → conflict 알림, refresh 요구 |
| MA5 | prefetch되지 않은 record id 접근 | "data not available offline" 에러 |
| MA6 | partner subcontractor profile, Case 필드 일부 hidden | LDS 응답에서 해당 필드 undefined, UI에서 노출 안 됨 |

### 9.4 Performance/load
- 200 pilot user → 4,000 user 단계 확장 시 prefetch storage size, sync time, conflict rate 측정.
- prefetch scope는 30일/Status active로 제한해 디바이스 storage 5MB 이내.

---

## 10. Rollout Plan

### 10.1 Phase 0 (pre-flight, 2주)
- LDS-only 모바일 컴포넌트 v1 (technicianWorkspaceMobile)
- Briefcase rule 정의 (FSL 사용 시 priming 룰 별도)
- Jest + Apex test 80%+ coverage

### 10.2 Phase 1 — pilot 200 user (4주)
- 모바일/desktop 분리 컴포넌트 deploy
- offline acceptance test 5종 sandbox 검증
- pilot 사용자 daily feedback
- KPI: offline crash 0, conflict 알림 ≤ 5%

### 10.3 Phase 2 — 4,000 user (8~12주)
- region별 staged rollout (NA → EU → APAC)
- monitoring dashboard (sync error rate, draft queue depth, prefetch lag)
- 문서/교육 (offline 한계, conflict 핸드 procedure)

### 10.4 KPIs
| 지표 | 목표 |
|------|------|
| offline session crash rate | < 0.1% |
| sync conflict rate | < 5% (entitlement) |
| offline → online sync 평균 시간 | < 30s |
| prefetch storage per user | < 5MB |
| desktop p95 query time | < 1.5s |
| Mobile load p95 | < 2s |

---

## 11. 위험 / Anti-pattern

| 영역 | Anti-pattern | 왜 안 됨 | 대안 |
|------|--------------|---------|------|
| Data source | `lightning/uiGraphQLApi` 모바일에 사용 | offline 캐시 X — 본 case의 직접 원인 | LDS만 사용 |
| Refresh | mutation 후 무조건 `refreshApex` | offline에서는 동작 X | LDS는 자동 invalidate, 환경별 분기 |
| Conflict | client-only 비교 | offline 캐시는 stale → false negative | server-side `closeWithFreshness` |
| Permission | client에서 region 분기 (UI hide만) | 서버가 필드 강제 안 하면 우회 | 서버 USER_MODE + permset |
| Test | happy path만 Jest | offline/conflict/perms 미검증 | acceptance test 5종 + Jest 8종 |
| Component | 한 컴포넌트가 두 source 모두 직접 호출 | 분기 늘어 버그 | `dataService` 추상화 |
| Mutation | Apex 직접 DML로 LDS bypass | LDS 캐시 stale | LDS API 우선 (DML 필요시도 Apex가 LDS-friendly) |
| GraphQL | 모바일에서 GraphQL fallback 무시 | crash | 환경 감지 후 LDS path 강제 |

---

## 12. 산출 매핑

1. **Data access decision record** → §2
2. **LWC/data service architecture** → §3
3. **GraphQL/query 예시 / pseudo-code** → §3.2 LWC + §4 GraphQL
4. **offline sync/conflict strategy** → §6
5. **테스트 전략 / rollout plan** → §9, §10

---

## 13. 알려진 한계 / 후속

- Salesforce가 향후 GraphQL의 mobile offline cache를 지원하면 본 결정 재평가.
- LDS draft queue의 conflict resolution UI는 Salesforce platform에 의존 — 커스터마이즈 어려움.
- prefetch scope이 잘못 설계되면 디바이스 storage/배터리 영향 — Briefcase rule을 운영 중 측정/조정.
- region별 FLS 변경 시 LDS 캐시가 stale → 사용자 logout/login 권장. 운영 안내 필수.
