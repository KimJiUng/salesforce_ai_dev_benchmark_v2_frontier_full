# HARD-SF-004 — Universal Grid Engine: 공통화 vs 비공통화 설계

## 0. 요지 (TL;DR)

> **"Universal Grid Engine = 거대한 모놀리식 컴포넌트"가 아니라, 얇은 데이터/상태 계층 + 화면별 얇은 view 컴포넌트의 조합이다.**
> 6주 안에 v1으로 **(a) 데이터 서비스 1개 (b) base/data grid 2종 (c) 공통 utility(상태/에러/export/FLS)** 만 deliver한다.
> 화면 5개 중 v1으로는 **#1 Account Risk Grid + #2 Renewal Forecast Grid** 2개만 마이그레이션한다.

---

## 1. 가정 (Assumptions)

| # | 가정 | 리스크 |
|---|------|--------|
| A1 | 기존 컴포넌트들은 모두 LWC 기반(`accountRiskTable`은 custom HTML, `renewalForecastDatatable`은 `lightning-datatable`, `contractClauseViewer`는 custom row-span)이며 standard Lightning Experience에서 호스팅 | Aura 호스트, Mobile App, Experience Cloud 모두 운영 중일 수 있음 — page target별 성능 차이 발생 가능 |
| A2 | "External objects" (#4 Partner Order Grid)는 Salesforce Connect/OData 기반이고 SOQL이 동작하지만 일부 절(GROUP BY, LIMIT/OFFSET 페이지네이션)이 제한됨 | external 데이터소스가 cursor 기반 페이지네이션을 지원해야 무한스크롤 가능 |
| A3 | "Formula columns"(#5)는 server side formula field 또는 client side 계산 두 가지 모두를 의미할 수 있으나, 정확한 결과를 위해 **server side formula 또는 invocable Apex**를 우선 | client 계산은 FLS·통화·세션 timezone 일관성 문제 |
| A4 | "Print to PDF"(#3)는 Salesforce 표준 print preview 또는 `window.print` 수준이며 Apex 기반 PDF generation은 v2 이후 | LWC에서 Visualforce PDF 호출 패턴을 v2로 분리 |
| A5 | Export는 CSV(v1) + XLSX(v2). 큰 row(>10k)는 server-side 비동기 export로 분리 | client-side만 두면 governor/브라우저 한계 |
| A6 | "Audit"는 누가 어떤 record를 어떤 컬럼에 대해 조회/수정했는지를 의미. Field Audit Trail은 별도(과금) | 기본은 EventLogFile + custom `Grid_Audit_Event__e`(Platform Event) 사용 |

---

## 2. 핵심 판단: 공통화 vs 비공통화

| 항목 | 공통화? | 이유 |
|------|---------|------|
| **Row 렌더 (table tag, virtualization, keyboard)** | **Yes (base layer)** | 모든 화면이 필요. lightning-datatable이 제공 못 하는 것(merged rows, large 5k row)도 공통 base가 흡수 |
| **컬럼 정의 메타데이터(label, type, width, sortable, exportable, FLS)** | **Yes** | 일관된 스키마 — type 시스템화 |
| **데이터 fetch (`@AuraEnabled` + USER_MODE + 페이징)** | **Yes** | "duplicate SOQL across controllers" 버그의 핵심. 단일 `GridDataService` |
| **상태 (loading/empty/error/no permission)** | **Yes** | "inconsistent empty/error/loading" 버그 직접 해결 |
| **Save 후 cache 무효화 (refreshApex / wire refresh)** | **Yes** | "stale cache after save" 버그 직접 해결 |
| **Export (CSV: FLS 제외 후 직렬화)** | **Yes** | "exported CSV includes fields hidden by FLS" 버그 — server side만 export 허용 |
| **Inline edit (draft, validation, save)** | **Yes (편집 가능 grid 한정)** | datatable 기반이지만 에러 핸들링 패턴은 strict하게 통일 |
| **Group by(#1)** | **Hybrid** | base grid가 group renderer slot 제공, 화면별 group key/badge는 외부 |
| **Row spans / merged cells (#3)** | **No (별 컴포넌트)** | datatable 기반 grid로는 v1에 무리. v2에서 별 view 추가 |
| **Infinite scroll + external objects (#4)** | **Hybrid** | base grid에 cursor pagination slot. external 어댑터는 별도 |
| **Bulk paste / Undo-Redo (#5)** | **No (v3)** | 복잡도/리스크 매우 높음, 사용자 적음 |
| **Rich text preview (#3)** | **No** | 화면별 detail panel — view 자체가 다른 UX |
| **Row-level badges (#1)** | **공통 slot/named-template** | base가 cell renderer slot 노출 |
| **Dependent picklists (#2)** | **Hybrid** | UI API `getPicklistValues` 호출은 공통 utility, 의존 규칙은 화면별 |
| **PDF print (#3)** | **No** | 별 entry point (`@api print()` 메서드 권장) |
| **Mobile support (#4)** | **공통 base에 책임** | base가 responsive + lightning-datatable mobile fallback |
| **Audit logging** | **Yes** | 단일 `GridAuditService` (Platform Event publish) |

---

## 3. 추천 아키텍처

```
┌─────────────────────────────────────────────────────────────┐
│  Screen LWC (per screen, ~150~300 lines)                   │
│  e.g. accountRiskGrid, renewalForecastGrid, ...            │
│  - 화면별 column metadata                                   │
│  - 화면별 비즈니스 룰(validation, badge calc)               │
│  - <c-data-grid ... slots for badges/empty/...>             │
└──────┬─────────────────────────────────────────┬────────────┘
       │ uses                                     │ uses (advanced)
       ▼                                          ▼
┌─────────────────────┐               ┌─────────────────────────┐
│  c-data-grid (LWC)  │               │  c-merged-row-view (LWC)│
│  - lightning-datatable wrapper      │  - row-span layout      │
│  - virtualization, keyboard nav     │  - rich text cell       │
│  - inline edit (when editable=true) │  - print()              │
│  - loading/empty/error/no-perm      │  - v2 deliverable       │
│  - row select, group, badge slot    │                         │
│  - FLS-aware export (CSV)           │                         │
└──────┬──────────────────────────────┴──────┬──────────────────┘
       │ wires/imperative                       │
       ▼                                        ▼
┌──────────────────────────────────────────────────────────────┐
│  Front-end Service Layer (modules)                          │
│  - gridDataAdapter.js  (wire LDS or Apex per source)        │
│  - gridStateController.js (loading/error/empty FSM)         │
│  - gridExport.js (CSV builder respecting FLS-stripped data) │
│  - gridAudit.js (publish view/edit events)                  │
│  - picklistDeps.js (UI API getPicklistValues)               │
└──────┬───────────────────────────────────────────────────────┘
       │ Apex
       ▼
┌──────────────────────────────────────────────────────────────┐
│  Apex Service Layer                                         │
│  - GridDataService  (single entry: query, page, save)       │
│      * USER_MODE + bind 변수, FLS-stripped DTO              │
│      * source adapter: SObjectAdapter, ExternalAdapter      │
│  - GridSaveService  (record draft commit, partial errors)   │
│  - GridExportService (server side >5k rows → ContentVersion)│
│  - GridAuditService  (Platform Event publish)               │
└──────────────────────────────────────────────────────────────┘
```

### 3.1 책임 분리 원칙
- **`c-data-grid`는 "범용 grid 컴포넌트"가 아니다.** lightning-datatable의 wrapper + 결손 기능 보강.
- 모든 화면은 자기 LWC를 가지며, **column metadata와 비즈니스 룰만 책임**진다.
- 화면별 LWC는 절대 직접 SOQL을 호출하지 않는다 (`GridDataService` 통과 강제).
- `c-data-grid`는 inline edit가 켜졌을 때만 datatable의 `draftValues` 패턴을 노출한다(편집 코드 경로의 단일 소스).

### 3.2 화면별 v1/v2/v3 매핑
| 화면 | v1 | v2 | v3 |
|------|----|----|----|
| #1 Account Risk Grid | ✅ data-grid 마이그레이션 (group, badge slot, CSV export) | virtualization 5k → 50k rows | — |
| #2 Renewal Forecast Grid | ✅ inline edit + dependent picklist + validation | server-side validation 통합 | — |
| #3 Contract Clause Grid | — (현 상태 유지) | merged-row-view 신규 컴포넌트 + PDF | rich text 인라인 편집 |
| #4 Partner Order Grid | — | external adapter + cursor 페이지네이션 + 모바일 | — |
| #5 Admin Mapping Grid | — | formula 컬럼(서버 invocable) | bulk paste / undo-redo |

→ v1은 **2개 화면 + 공통 인프라**만 deliver. PM의 "one universal" 요구는 **인프라(서비스/base 컴포넌트)** 한 벌이라는 의미로 재정의.

---

## 4. 컴포넌트 API (스켈레톤)

### 4.1 `c-data-grid` 의 공개 API
```js
// dataGrid.js (요지)
import { LightningElement, api } from 'lwc';
import { fetchPage, savePage, exportCsv } from 'c/gridDataAdapter';
import { computeState } from 'c/gridStateController';
import { logView } from 'c/gridAudit';

export default class DataGrid extends LightningElement {
    /** 화면이 알려주는 메타데이터 */
    @api title;
    @api columns;            // [{ fieldName, label, type, editable, sortable, exportable, formatter }]
    @api keyField = 'Id';
    @api source;             // { kind: 'apex', method: 'AccountRiskController.list', params: {...} }
                             // | { kind: 'lds', recordIds: [...] }
                             // | { kind: 'external', adapter: 'PartnerOrders' }

    /** 동작 토글 */
    @api editable = false;
    @api selectable = false;
    @api groupBy;            // 컬럼 fieldName, 없으면 group 안 함
    @api pageSize = 100;
    @api enableExport = false;

    /** Slot 이름 */
    //  - empty       : 빈 상태 커스텀 메시지/CTA
    //  - error       : 에러 표시 커스텀
    //  - row-badge   : 행별 badge 영역 (group 헤더, status 등)
    //  - cell-{name} : 컬럼별 커스텀 cell (badge, link, rich text 등)

    /** 이벤트 */
    //  - rowselect   { detail: { ids } }
    //  - rowsave     { detail: { drafts } }      (editable일 때만)
    //  - rowfail     { detail: { recordId, errors } }
    //  - export      { detail: { rowCount, sizeBytes } }

    @api async refresh() { /* gridDataAdapter cache invalidate + fetch */ }
    @api print()         { /* window.print on grid container */ }
}
```

### 4.2 화면 LWC 예 (`accountRiskGrid`)
```js
import { LightningElement, api } from 'lwc';

const COLUMNS = [
    { fieldName: 'Name',          label: 'Account',     type: 'text',     sortable: true,  exportable: true },
    { fieldName: 'Region__c',     label: 'Region',      type: 'text',     sortable: true,  exportable: true },
    { fieldName: 'RiskScore__c',  label: 'Risk',        type: 'number',   sortable: true,  exportable: true,
      formatter: v => v >= 80 ? 'High' : v >= 50 ? 'Med' : 'Low' },
    { fieldName: 'Open_Pipeline__c', label: 'Pipeline', type: 'currency', sortable: true,  exportable: true }
];

export default class AccountRiskGrid extends LightningElement {
    columns = COLUMNS;
    source = {
        kind: 'apex',
        method: 'AccountRiskController.list',  // single Apex entry — 다른 화면이 자기 SOQL 짜지 못하게
        params: {}
    };
    groupBy = 'Region__c';
}
```
```html
<template>
    <c-data-grid title="Account Risk"
                 columns={columns}
                 source={source}
                 group-by={groupBy}
                 enable-export>
        <span slot="row-badge" if:true={isHigh}>
            <lightning-badge label="High Risk" variant="error"></lightning-badge>
        </span>
    </c-data-grid>
</template>
```

### 4.3 Front-end service layer

#### `gridStateController.js` (FSM — "inconsistent loading/empty/error" 버그 직격)
```js
// 모든 grid가 동일한 4-state machine을 사용한다. 화면별로 따로 짜지 못하게 강제.
export const State = Object.freeze({
    LOADING:  'loading',
    EMPTY:    'empty',
    READY:    'ready',
    ERROR:    'error',
    NOPERMS:  'noperms'
});
export function computeState({ data, error, loading }) {
    if (loading) return State.LOADING;
    if (error)   return error.body?.errorCode === 'INSUFFICIENT_ACCESS_OR_READONLY'
                    ? State.NOPERMS : State.ERROR;
    if (!data || data.length === 0) return State.EMPTY;
    return State.READY;
}
```

#### `gridDataAdapter.js` (cache 무효화 — "stale after save" 버그 직격)
```js
import { refreshApex } from '@salesforce/apex';
const wires = new WeakMap();
export function registerWire(component, wireResult) { wires.set(component, wireResult); }
export async function refreshAfterSave(component) {
    const r = wires.get(component);
    if (r) return refreshApex(r);   // wire 결과 캐시 무효화
}
```

#### `gridExport.js` (FLS — "CSV includes hidden fields" 버그 직격)
```js
// IMPORTANT: 클라이언트는 절대 자기가 본 적 없는 필드를 export하지 않는다.
// 서버가 stripInaccessible 한 결과만 들어옴 → exportable=true 표시된 컬럼만 직렬화.
export function buildCsv(rows, columns) {
    const exportable = columns.filter(c => c.exportable);
    const head = exportable.map(c => quoteCsv(c.label)).join(',');
    const body = rows.map(r =>
        exportable.map(c => quoteCsv(r[c.fieldName] ?? '')).join(',')
    ).join('\n');
    return head + '\n' + body;
}
function quoteCsv(v) {
    const s = String(v).replace(/"/g, '""');
    return `"${s}"`;
}
```

> **5,000+ 행 export는 서버 비동기 경로**(`GridExportService.startExport(...)`)로 우회. 클라이언트 CSV는 ≤5,000행 가드.

### 4.4 Apex `GridDataService` (단일 진입)
```apex
public with sharing class GridDataService {
    /**
     * 모든 grid의 단일 진입점. 화면별 controller는 thin wrapper로 이 메서드를 부른다.
     * - WITH USER_MODE로 sharing/CRUD/FLS 강제
     * - bind only, allow-list로 정렬/필터 검증
     * - DTO는 stripInaccessible로 한 번 더 정제
     */
    @AuraEnabled(cacheable=true)
    public static GridResponse query(GridRequest req) {
        validate(req);
        SourceAdapter adapter = AdapterFactory.get(req.sourceKey);   // SObject vs External
        List<SObject> records = adapter.query(req);                  // USER_MODE + bind
        SObjectAccessDecision d = Security.stripInaccessible(AccessType.READABLE, records);
        GridAuditService.publishView(req.sourceKey, records.size());
        return GridResponse.from((List<SObject>) d.getRecords(), req.columns,
                                 d.getRemovedFields());              // FLS-aware
    }
    @AuraEnabled
    public static GridSaveResponse save(GridSaveRequest req) {
        validate(req);
        return GridSaveService.save(req);   // partial success, error per row
    }
    public class GridRequest { @AuraEnabled public String sourceKey;
        @AuraEnabled public List<String> columns; @AuraEnabled public Map<String,Object> filters;
        @AuraEnabled public String sortField; @AuraEnabled public String sortDir;
        @AuraEnabled public Integer pageSize; @AuraEnabled public String cursor; }
    public class GridResponse { @AuraEnabled public List<Map<String,Object>> rows;
        @AuraEnabled public String nextCursor; @AuraEnabled public List<String> removedFields; }
    public class GridSaveRequest { @AuraEnabled public String sourceKey;
        @AuraEnabled public List<Map<String,Object>> drafts; }
    public class GridSaveResponse { @AuraEnabled public Integer succeeded;
        @AuraEnabled public List<Map<String,Object>> failures; }
    private static void validate(Object req) { /* allow-list, FLS, bind 변수 변환 */ }
}
```
- `sourceKey`는 Custom Metadata `Grid_Source__mdt`에서 정의 (`Account_Risk`, `Renewal_Forecast` 등) → SOQL 본문은 metadata로부터 안전하게 build, 화면 LWC는 SOQL을 모르고 살 수 있음.
- `removedFields`를 LWC가 받아 export 대상에서 자동 제거 → "CSV에 hidden 필드" 버그 재발 방지.

---

## 5. "기존 버그 재발 방지" 설계 장치

| 버그 | 재발 방지 설계 |
|------|---------------|
| Stale cache after save | grid는 항상 `wires.set` → `refreshApex`. 화면 LWC가 직접 `imperative call → DOM 갱신` 패턴을 쓰지 못하게 ESLint rule(`no-imperative-grid-fetch`) + code review checklist |
| Duplicate SOQL across controllers | **`GridDataService.query` 외 SOQL 금지**. 신규 controller 작성 시 PR 템플릿에 "uses GridDataService?" 체크박스. Custom Metadata `Grid_Source__mdt`에 등록된 source만 허용. ApexLink CI 검사로 `[SELECT ...]` 새로 추가되면 grid 폴더에선 fail. |
| Inconsistent empty/error/loading | `computeState` FSM이 유일한 state 결정 함수. 화면 LWC는 state 분기를 직접 안 짜고 `c-data-grid`가 slot으로 노출. |
| Export CSV includes FLS-hidden | export는 server에서 받은 row만 사용 + `exportable: true` 컬럼만. 5k+는 서버 export. server response의 `removedFields` 표시까지 활용. |

---

## 6. 보안/감사 (Security & Audit)

| 영역 | 설계 |
|------|------|
| Sharing | 모든 Apex `with sharing` + `WITH USER_MODE` |
| FLS | DTO는 `stripInaccessible` 통과. 클라이언트가 받은 컬럼 ⊆ 권한 컬럼 |
| SOQL injection | 동적 SOQL 0건 (metadata 기반). 사용자 입력 → `Map<String,Object>` bind |
| Audit | view/edit/export 이벤트마다 `Grid_Audit_Event__e` (Platform Event) publish, BigObject `Grid_Audit__b`로 90일 보관 |
| External (#4) | external adapter는 USER_MODE 미지원이므로 **명시적 ACL** + sharing rule + endpoint별 Named Credential |
| Mobile | LWC는 mobile target 명시(`lightning__RecordPage`, `lightningCommunity__Page` 등). offline은 LDS 어댑터로만(이 grid는 offline 비대상으로 v1) |

---

## 7. 테스트 전략

### 7.1 Apex
| 대상 | 테스트 |
|------|--------|
| `GridDataService.query` | USER_MODE 동작, allow-list 검증, sourceKey unknown reject, bind injection 방어 |
| `GridSaveService` | partial success, validation rule 위반 row만 fail, row error message 그대로 응답 |
| `GridExportService` (v2) | 5k+ rows async, FLS-stripped 결과만 CSV |
| `GridAuditService` | Platform Event publish 회수 = 1, payload schema 검증 |

### 7.2 LWC Jest
| 대상 | 테스트 |
|------|--------|
| `c-data-grid` | 4-state(empty/loading/error/noperms/ready) 렌더 분기, slot 주입, `@api refresh()` 호출 시 wire refresh 발화, export 호출 시 `gridExport.buildCsv` 결과가 hidden 컬럼 미포함 |
| `accountRiskGrid` | column meta, group key, badge slot 통과 |
| `renewalForecastGrid` | inline edit draft → save 이벤트 → partial 실패 row UI |
| `picklistDeps.js` | UI API mock으로 의존 picklist 값 필터링 |

### 7.3 Accessibility
| 항목 | 검증 |
|------|------|
| 키보드 네비게이션 | `lightning-datatable` 기반이면 자동. 커스텀 row-span view(`c-merged-row-view`)는 별 audit |
| SR 라벨 | 모든 컬럼 `label`, badge slot에 `aria-label` 권장 |
| Focus order | print 모드/edit 모드 진입 시 focus restore 테스트 (Jest + axe-core CLI in CI) |

### 7.4 성능
| 시나리오 | 목표 |
|----------|------|
| 5,000행 group + sort | 첫 paint < 1.5s in mid-tier laptop |
| inline edit 저장 200 drafts | < 3s, partial 결과 표시 |
| CSV export 5,000행 client | < 5s |
| External grid 50 page scroll (#4, v2) | scroll lag < 100ms |

---

## 8. 6주 Delivery Plan

| 주 | 산출물 | 마일스톤 |
|----|--------|----------|
| W1 | 아키텍처 sign-off, `Grid_Source__mdt` 모델, `GridDataService.query` 골격, ESLint rule 'no-direct-soql-in-grid-folder' | 디자인 리뷰 통과 |
| W2 | `c-data-grid` v1 (read-only, group, slot, 4-state), `gridStateController/gridDataAdapter` | Storybook/component test |
| W3 | `GridDataService` USER_MODE + stripInaccessible + allow-list, audit event, `accountRiskGrid` 마이그레이션 | 기능 시연 #1 |
| W4 | inline edit + draftValues + partial save in `c-data-grid`, `renewalForecastGrid` 마이그레이션 (의존 picklist 포함) | 기능 시연 #2 |
| W5 | CSV export (FLS-aware), accessibility audit, perf bench(5k rows), bug fix | UAT 시작 |
| W6 | UAT 피드백 반영, 운영 모니터링 dashboard(Audit BigObject + EventLog), prod release | GA |

### 8.1 의도적으로 v1에서 제외
- merged-row-view (#3), external adapter (#4), formula columns (#5), bulk paste/undo-redo (#5), PDF generation (#3), client-side virtualization 50k+ rows.

### 8.2 리스크 & 완화
| 리스크 | 영향 | 완화 |
|--------|------|------|
| `lightning-datatable`로 5,000+ rows 화면 #1이 느림 | UX 불만 | v1은 server pagination 200/page + group lazy load. v2 virtualization 검토 |
| `accountRiskTable` 1,200 lines JS 마이그레이션 시 동등성 누락 | 기능 누락 | spec gold-file 만들어 (input → output) regression 비교 |
| dependent picklist 의존 규칙이 화면별로 상이 | 공통화 실패 | `picklistDeps`는 utility만, 규칙은 screen JS에 |
| External objects 페이지네이션 제약 | #4 무한 스크롤 불가 | v2로 미루고 외부 OData cursor 합의 후 진행 |
| audit event 폭증으로 Platform Event 한도 | 운영 리스크 | view 이벤트는 sampling(1/N) + 편집/export는 100% |
| PM이 v1 범위 밀어붙임 | 일정/품질 | v1 scope을 lock하고 v2 timeline을 같이 commit |

---

## 9. 자주 나오는 안티패턴 (Do-Not 목록)

1. **`c-data-grid`에 화면별 컬럼/룰을 추가**하지 않는다. (수가 100개 단위로 늘어남 → "거대한 grid")
2. **화면 LWC에서 `@wire` Apex SOQL 호출**을 추가하지 않는다. (`GridDataService` 통과 강제)
3. **`renderedCallback`에서 데이터 mutation/SOQL trigger** 금지.
4. **`lightning-datatable`의 `draftValues`를 무시하고 자체 edit state 만들기** 금지 — 에러 핸들링 중복으로 이미 버그 발생 이력.
5. **CSV/엑셀 export를 클라이언트에서 자체 구현** 금지 — `gridExport.js`만 사용.

---

## 10. 산출 요약 매핑

1. **공통화/비공통화 판단표** → §2
2. **추천 architecture** → §3
3. **컴포넌트 API/스켈레톤** → §4
4. **테스트 전략** → §7
5. **6주 delivery + 리스크** → §8

이 설계는 "PM의 universal" 요구를 **공통 인프라(서비스 + base 컴포넌트)**로 재해석하고, "UX의 화면별 자유"를 **화면 LWC 분리 + slot 패턴**으로 보장하며, "Security의 audit"을 **단일 진입점 + Platform Event**로 충족한다. 6주 안에 의미 있는 첫 버전을 release하면서 v2/v3 로드맵을 명시화하여 향후 확장을 잠근다.
