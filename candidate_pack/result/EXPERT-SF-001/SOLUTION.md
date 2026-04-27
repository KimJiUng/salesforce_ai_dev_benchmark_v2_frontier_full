# EXPERT-SF-001 — Enterprise Quote-to-Cash Salesforce Architecture

## 0. Executive summary

> **Salesforce = "system of engagement & operational workflow"**, **ERP = "system of record for invoice/payment/tax"**.
> 분리 경계는 **Order/Subscription을 Salesforce가 commit, Invoice/Payment는 ERP가 commit**하는 지점.
> 회사가 6개월 안에 Phase 1을 launch하려면 **모든 customizing을 신규로 시도하지 말고**, (a) 데이터 모델 + 통합 파이프라인 + sharing 모델 + 트리거 프레임워크 한 벌만 v1으로 단단히 만들고, (b) "이전 파일럿 실패 원인(quarter-close lock)"을 반드시 staging-기반 비동기 통합으로 풀어야 한다.

이 문서는 **ADR(Architecture Decision Record) 형식**으로 핵심 결정을 정리하고, 데이터/통합/sharing/LDV/운영/테스트/배포/리스크/로드맵을 차례로 다룬다.

---

## 1. 가정 (Assumptions)

| # | 가정 | 리스크 |
|---|------|--------|
| A1 | Salesforce 라이선스: Sales/Service Enterprise+ 800석, Partner Community Plus 3,500석, ERP 사용자 80은 Salesforce 라이선스 없음 | Partner license 종류에 따라 sharing 모델·LDV 영향 다름 |
| A2 | ERP는 OData 또는 REST 제공. 비대화식 통합은 outbound from SF + inbound webhook 양방향 | 일부 ERP는 file-based EDI만 지원 — 그런 경우 v1에 EDI gateway middleware(MuleSoft/Workato 등) 도입 필요 |
| A3 | 데이터 residency는 EU/APAC를 위해 region별 org 분리(Hyperforce region) 또는 region-suffix 객체 + sharing scope | residency 요구가 강하면 다중 org 모델 필요 (cost↑) |
| A4 | "12M subscription line history"와 "90M usage events/year"는 Big Object/External Object 후보 | LDV 임계점 |
| A5 | CPQ/Billing 라이선스는 별도 (Salesforce CPQ + Revenue Cloud) | 라이선스 미보유 시 custom으로 대체. 본 답안은 **CPQ 미가정**, custom 객체로 풀음 |

---

## 2. 책임 경계 (System Boundaries)

```
┌─────────────────────────────────────────────────────────────┐
│  SALESFORCE (System of Engagement, Operational Workflow)   │
│  - Account, Contact, Opportunity, Quote, Order              │
│  - Subscription, Asset, Entitlement, Case                   │
│  - 가격 책정 (Quote 단계, list price + discount approval)    │
│  - Order commit (계약 체결 시점)                            │
│  - Service workflow (Case, Entitlement)                     │
│  - Customer & Partner UX                                    │
└─────────────────────────────────────────────────────────────┘
              │ Outbound: Order Created/Updated event
              │ Inbound: Invoice Posted, Payment Received event
              ▼
┌─────────────────────────────────────────────────────────────┐
│  ERP (System of Record for Invoice/Payment/Tax)            │
│  - Invoice generation, tax calc, multi-currency posting    │
│  - AR ledger, payment matching                             │
│  - Revenue recognition (정책 따라 SF or ERP)               │
│  - Master tax rules                                        │
└─────────────────────────────────────────────────────────────┘
```

| 도메인 | Salesforce | ERP |
|--------|-----------|-----|
| Account/Customer master | **SOR for engagement** (CRM 360) | mirror via Account_External_Id__c |
| Subscription | **SOR** | mirror for billing |
| Order | **SOR (commit)** | downstream invoice trigger |
| Invoice | mirror (read-only summary on Account) | **SOR** |
| Payment | mirror (status only) | **SOR** |
| Pricing rules | engagement(Quote) | tax/regulatory |
| Tax | — | **SOR** |
| Usage events | aggregated (Big Object/External Object) | optional ledger |

### 경계 결정의 사유
- "이전 pilot 실패 = invoice sync가 Account/Contract lock"의 직접 원인은 ERP→SF 동기화가 transaction에서 같은 Account/Contract를 동시에 update했기 때문. → **invoice 본체는 ERP가 보관**, SF에는 **요약 필드만** 비동기로 사후 반영(staging+queueable). lock 충돌 면적 최소화.

---

## 3. ADR 1 — 데이터 모델 (Core Schema)

### 3.1 객체 모델
```
Account (1) ── Subscription__c (M)
   │           ├── Subscription_Line__c (M)  -- 가격, 수량, 기간
   │           └── Asset (M)                  -- 표준 Asset
   │
   ├── Opportunity (M)
   │      └── Quote (M)
   │            └── QuoteLineItem (M)
   │
   ├── Order (M)                              -- standard
   │      └── OrderItem (M)
   │
   ├── Contract (M)
   │
   ├── Entitlement (M)
   │      └── Case (M)
   │
   └── Account_Summary__c (1)                 -- detached rollup target
              └── ARR__c, Open_Pipeline__c,
                  Active_Asset_Count__c,
                  Unpaid_Invoice_Total__c (ERP mirror),
                  Last_Invoice_Sync_At__c
```

### 3.2 핵심 필드
| 객체 | 필드 | 타입 | 비고 |
|------|------|------|------|
| Account | `External_Id__c` | Text(64) Unique External Id | ERP↔SF 매핑 |
| Account | `Region__c` | Picklist (NA/EU/APAC/LATAM/MEA) | sharing scope |
| Account | `Strategic__c` | Checkbox | 빠른 처리 fast lane |
| Account_Summary__c | (위 필드들) | Numbers | **Account에 직접 rollup 안 함** — sharing recalc 영향 회피 |
| Subscription__c | `External_Id__c` | Text Unique | ERP idempotent |
| Subscription__c | `Status__c` | Picklist (Active, Suspended, Cancelled, Churned) | |
| Subscription_Line__c | `Period_Start__c`, `Period_End__c`, `MRR__c`, `ARR__c` | | rollup 원천 |
| Order | `External_Id__c` | Text Unique | invoice trigger 키 |
| Invoice_Mirror__c (옵션) | `External_Id__c`, `AccountId`, `Status`, `Amount` | | ERP에서만 받음, SF는 summary용 |
| Rollup_Recalculation_Request__c | `Account__c` Lookup, `Status__c` | LDV staging | HARD-SF-001 패턴 |
| Integration_Message__c | `Topic__c`, `Idempotency_Key__c` (Unique), `Payload__c`, `Status__c`, `Attempt__c`, `Next_Attempt_At__c`, `Last_Error__c` | | HARD-SF-002 패턴 |

### 3.3 OWD & Sharing
| 객체 | OWD | Sharing 모델 |
|------|-----|--------------|
| Account | Private | Role hierarchy + Territory Management 2.0 + Region별 sharing rule |
| Opportunity | Controlled by Parent | Account 따라감 |
| Quote | Controlled by Parent | Account 따라감 |
| Contract | Private | Account 따라감 + Apex Managed Sharing(법무 별도) |
| Subscription__c | Controlled by Parent (Account) | partner 노출 시 별도 검토 |
| Subscription_Line__c | Master-Detail (Subscription__c) | parent 따라감 |
| Asset | Controlled by Parent | |
| Entitlement | Controlled by Parent | |
| Case | Private | Account + Owner + Queue |
| Account_Summary__c | Private | Account와 1:1 sharing rule (또는 Account 따라가는 lookup share) |
| Integration_Message__c | Private | Integration ops permission set만 read |
| Rollup_Recalculation_Request__c | Private | system permset만 |

### 3.4 (중요) Account 직접 rollup 회피
- 사용자 요청: "ARR, open pipeline, active assets, unpaid invoices를 Account에 rollup".
- **Account에 직접 rollup 안 한다.** 이유: Account는 territory/role/sharing recalculation의 primary key — Account row update가 sharing recalc를 트리거할 수 있고 sharing 12M+ row에서 hours 단위 cost. (`incident_and_risk_notes.md`의 "Account sharing recalc takes hours" 직접 영향)
- 대신 `Account_Summary__c`(detached lookup) + non-Account-cascading sharing rule로 분리. UI는 lookup으로 표시.
- 자세한 LDV 패턴은 §6.

---

## 4. ADR 2 — 통합 (Integration) 패턴

### 4.1 패턴 매트릭스
| 흐름 | 패턴 | 이유 |
|------|------|------|
| SF → ERP: Order commit → Invoice 생성 트리거 | **Outbound 비동기 (Platform Event/Queueable + idempotency staging)** | quarter-close 시 Account/Contract lock 회피 (HARD-SF-002 패턴) |
| ERP → SF: Invoice posted, Payment received | **Inbound 비동기 (Apex REST endpoint → staging → worker)** | SF DML이 user transaction과 충돌 안 함 |
| ERP → SF: Account master update | **Inbound batch (nightly + delta CDC)** | account churn 빈도 ↑ |
| SF → 외부 PDF/문서 서비스 | **Named Credential + Queueable** | callout limit 관리 |
| Usage events → SF | **Big Object 또는 External Object** | 90M/yr → 표준 객체로는 부적합 |
| Salesforce 내부 trigger fan-out | **단일 trigger handler (Trigger Framework v1)** | unmanaged framework 4개 → 통합 |

### 4.2 핵심 원칙
1. **Idempotency 모든 inbound**: External_Id + payload hash. 재전송 시 dedup.
2. **Staging-first**: ERP에서 받는 data는 transactional table(`Integration_Message__c` or 도메인별 staging)에 저장 후 worker가 원본 객체로 commit.
3. **Lock 분리**: 같은 transaction에서 sales user가 update 중인 record를 integration이 동시에 update하지 않음. worker가 `FOR UPDATE` + 짧은 transaction으로 처리.
4. **Named Credential**: 모든 outbound. credential rotation 가능.
5. **Replay-safe**: ERP가 동일 invoice를 두 번 보내도 SF mirror가 1건. payment status는 idempotent UPDATE.

### 4.3 ERP↔SF 흐름 — Order to Invoice (predominant)
```
[SF Order created/updated]
  └─ trigger writes Integration_Message__c { topic='OrderToErp', key=orderExtId }
        ─ Status='Pending', Attempt=0
[Scheduler 1분 cron + Worker Queueable]
  └─ FOR UPDATE drains pending → POST to callout:ERP_NC/orders
        on 200: Status=Done
        on 5xx/timeout: Failed, exponential backoff
        on 4xx: Poison + alert
[ERP processes invoice → posts Invoice]
  └─ ERP webhook → SF Apex REST /invoiceWebhook
        - HMAC verification
        - upsert Invoice_Mirror__c by ExternalId
        - publish Inbound_Invoice_Event__e  (downstream rollup)
[Rollup Worker]
  └─ 동일 패턴(staging+queueable)으로 Account_Summary__c.Unpaid_Invoice_Total__c 업데이트
```

### 4.4 quarter-close lock 회피
- 본 패턴이 직접 풀어주는 부분:
  1. ERP의 invoice 데이터는 `Invoice_Mirror__c`로 들어가지 **Account/Contract 본체 update 없음**.
  2. summary는 `Account_Summary__c` (1:1 detached lookup) 비동기 update — Account row 자체는 unchanged.
  3. worker가 잡는 row만 `FOR UPDATE` — 사용자 transaction과 row scope이 다름.

---

## 5. ADR 3 — Sharing 모델

### 5.1 Internal users (sales/service)
- **Role hierarchy + Territory Management 2.0**: region별 매핑.
- Account/Opportunity/Case OWD = Private + sharing rule (region group → role).
- Quote/Order/Contract = Account에 따라가도록 컨트롤.
- 위험: TM2 rule 변경 시 sharing recalc cost. → recalc 작업은 **business hour 외 + scoped**. monitoring으로 latency 감시.

### 5.2 Partner Community Plus (3,500명)
- `User.AccountId` 기반 implicit share (Account/Contact/Asset/Case 표준).
- Quote, Subscription 등 custom 객체는 **OWD Private + sharing set 또는 sharing rule** ("Partner_Account__c=user의 Account").
- sharing set이 가장 효율 — sharing rule보다 recalc cost ↓.
- Partner가 보면 안 되는 필드(internal margin 등)는 **field-level security** + **per-profile DTO 분기**.
- Partner UX의 모든 endpoint는 `with sharing` + `WITH USER_MODE` 필수 (HARD-SF-003 참조).

### 5.3 Apex Managed Sharing
- 예: 특정 large-deal Contract에 법무 user를 ad-hoc 추가.
- 직접 `__Share` insert는 향후 OWD 변경 시 깨짐. **owner/role 변경 trigger에서 share 재계산** 명시.

### 5.4 Field-level Security
- DTO 패턴 + `Security.stripInaccessible(READABLE, ...)`로 LWC 응답 필터.
- discount %, internal note 등은 internal-only profile/permset에 한정.

---

## 6. ADR 4 — LDV Strategy

### 6.1 데이터 분류
| 데이터 | 양 | 전략 |
|--------|------|------|
| 30M 과거 invoice | History | **Salesforce에 갖고 오지 않음**. ERP가 SOR. SF에는 최근 N개월만 mirror (`Invoice_Mirror__c` rolling window) |
| 12M subscription line history | History | **Big Object** (`Subscription_Line_Hist__b`) — UI는 LWC로 BigObject query |
| 90M/yr usage events | Stream + aggregation | (옵션 1) External Object via OData (ERP 또는 cloud DW) — UI는 read-only<br>(옵션 2) Big Object + aggregate job nightly → Account_Summary__c.Usage_M3__c |
| Account 12.4M | OK | Skinny table 검토. Strategic flag로 fast lane (HARD-SF-001) |

### 6.2 Selectivity & Indexing
- 모든 staging 객체의 `Status__c`, `Next_Attempt_At__c`는 **인덱스화** (Salesforce Support 요청 또는 External Id 활용).
- `External_Id__c` Unique은 자동 인덱스.
- selective 필터 (`Status__c IN ('Pending','Failed') AND Next_Attempt_At__c <= NOW()`)는 selectivity threshold(보통 10%) 이내 유지 — 그 이상이면 chunk + skip pattern.

### 6.3 Account 직접 rollup 회피 (재강조)
- ARR/Open Pipeline/Active Assets/Unpaid Invoice 4개 모두 `Account_Summary__c`로 분리. roll-up summary field 사용 X (master-detail 필요 + LDV에서 cost ↑).
- 계산:
  - **ARR**: subscription_line의 active 합 → nightly batch + delta queueable.
  - **Open Pipeline**: Opportunity의 IsClosed=false 합 → trigger → staging → queueable (HARD-SF-001).
  - **Active Assets**: Asset 트리거에서 staging 큐.
  - **Unpaid Invoice**: ERP webhook → staging → queueable.
- 각 metric은 별 worker로 분리해 한 도메인 장애가 다른 metric을 막지 않음.

### 6.4 sharing recalc 영향 줄이기
- Territory 변경/role 변경은 모두 **off-peak 윈도우** scheduled.
- recalc latency가 길면 partial sharing rule을 nightly batch로 분할 (Salesforce 제공 chunk option).
- Account 본체 update를 트리거하지 않는 design (위 §3.4).

---

## 7. ADR 5 — Async / Locking

### 7.1 패턴 결정 트리
- **즉시 (sync)**: 단일 record / sub-second latency 필요한 UI rollup
- **비동기 즉시 (Queueable + Platform Event)**: 5분 SLA. trigger → staging → worker
- **비동기 batch (Database.Batchable + Schedulable)**: 시간 단위 SLA, LDV
- **비동기 미래 (@future)**: 단순한 fire-and-forget callout (현재는 Queueable이 더 우월)
- **Platform Event**: producer-consumer decoupling, retry built-in

### 7.2 Trigger Framework
- 단일 framework (예: Kevin O'Hara fflib 변형) 채택 + 모든 trigger 한 줄 dispatcher.
- 제거: 4개 unmanaged framework. 마이그레이션 시 trigger handler들을 표준 service 클래스로 추출.
- 모든 trigger handler는:
  - bulkified
  - context aware (insert/update/before/after)
  - bypass switch (`Trigger_Bypass__c` Custom Setting)
  - recursion guard (`static` set)

### 7.3 Locking 회피 원칙
- **Big rocks first**: rollup/integration 같은 큰 update는 staging + worker로 짧게 잡기.
- `FOR UPDATE`는 worker 측에서 chunk단위.
- Custom record locking 필요 시 `Approval.lock()`/`unlock()` 명시.
- Account/Contract 본체는 핵심 sales flow가 점유 — integration이 같은 row를 update하지 않게 분리(detached summary).

---

## 8. ADR 6 — Account Rollup 분류 (실시간 vs 비동기 vs 외부)

| Rollup | 분류 | 이유 |
|--------|------|------|
| Open Pipeline (sales) | **Trigger → staging → Queueable (5분 SLA)**, Strategic은 fast-lane | sales가 즉시 보고 싶어함. HARD-SF-001 패턴 |
| ARR (subscription) | **Nightly batch + delta queueable** | high volume, mid-day stale 허용 |
| Active Asset Count | **Trigger → staging → Queueable (15분 SLA)** | 변경 빈도 낮음 |
| Unpaid Invoice Total | **ERP webhook → staging → Queueable (5분 SLA)** | ERP가 SOR. lock 회피용 detached summary |
| Cases open (service) | **표준 roll-up summary는 OWD/MD 영향 → 사용 안 함**. 비동기 worker | service가 분 단위로 보고 싶어함 |
| Usage Total (이번 분기) | **External Object aggregate 또는 nightly aggregate to Account_Summary__c** | 90M events/yr, 실시간 불필요 |

---

## 9. ADR 7 — Partner Experience Cloud 보안 모델

### 9.1 라이선스/프로파일
- Partner Community Plus 권장 (Sharing rule 사용 가능, role hierarchy enable).
- Partner 전용 Profile + 다중 Permission Set (Quote-Read, Asset-Read, Case-Create 등).

### 9.2 가시성
- `User.AccountId` 기준 implicit share — Account/Contact/Asset/Case 표준.
- Quote/Order/Subscription/Asset:
  - OWD Private
  - **Sharing Set**: `Quote.Account__c` ↔ `User.AccountId` (가장 효율)
  - 또는 sharing rule "PartnerUsers public group → Account hierarchy" (용도별)

### 9.3 Apex/LWC 패턴
- 모든 Apex `with sharing` + `WITH USER_MODE`
- DTO만 반환 (Map/SObject 직접 노출 X)
- File 노출은 `ContentDocumentLink` USER_MODE + 표준 viewer URL
- (HARD-SF-003 참조)

### 9.4 추가 가드
- Guest user는 차단 (별도 Apex check)
- Audit: Login History + 중요 endpoint별 Audit event publish
- Rate limit: Custom limiter (Custom Setting 기반 token bucket) — 3,500 partners 폭주 대비

---

## 10. Phase 1/2/3 Roadmap

### 10.1 Phase 1 (6개월) — "Stable foundation"
| 주차 | 산출물 |
|------|--------|
| W1–W2 | ADR 사인오프, OWD 결정, Trigger Framework, sandbox/CI 파이프라인 |
| W3–W6 | 데이터 모델 (Account/Subscription/Order/Contract/Quote), Account_Summary__c, Integration_Message__c, Rollup_Recalculation_Request__c |
| W7–W10 | Outbound integration (SF Order → ERP), Inbound webhook (Invoice/Payment) — staging+worker |
| W11–W14 | Sales UX (Opportunity/Quote/Contract LWC), 단순 rollup (Open Pipeline + Asset count) — staging 패턴 |
| W15–W18 | Service UX (Case/Entitlement), SLA action (HARD-SF-008 패턴) |
| W19–W22 | Partner Experience Cloud (Account/Contact/Asset/Case 표준 + Quote read), security review |
| W23–W24 | UAT, performance test (LDV import dry-run), runbook, go-live |

### 10.2 Phase 2 (M7–M12) — "Depth & efficiency"
- ARR rollup nightly + delta
- Subscription line history → Big Object 마이그레이션
- 영업 자동화 (renewal forecast, churn signal)
- Approval workflow + Apex Managed Sharing (large deal)
- Mobile offline (SLA action LWC, sales pad)
- BI: CRM Analytics integration

### 10.3 Phase 3 (M13–M18) — "Scale & advanced"
- Usage events External Object + aggregate
- 멀티-region org strategy (residency 강도 따라)
- Self-service partner portal expansion (Quote create, Order tracking)
- AI/Einstein next-best-action
- Decommission spreadsheet legacy

---

## 11. Migration Strategy

### 11.1 데이터 이관
- ERP/스프레드시트 → SF: Account/Contact/Subscription master만 우선. Invoice는 mirror만 최근 24개월.
- 도구: Salesforce Bulk API 2.0, Data Loader CLI, sf data import.
- 검증: pre-import staging external table → SF dry-run → row count + checksum 비교.
- mapping 문서는 컬럼별 transform/format 명시 (currency, locale, date).

### 11.2 Cutover 전략
- "Big Bang vs Phased" — Phased 채택. region별 (NA Phase 1.1 → EU Phase 1.2 → APAC Phase 1.3) 또는 사용자 그룹별.
- 24h freeze window + delta replay queue.
- Rollback: ERP는 SOR 유지, SF rollback이 financial impact 0. 단 sales workflow가 spreadsheet로 일시 복귀 — runbook 필수.

### 11.3 Trigger framework 마이그레이션
- 4개 unmanaged framework → 1개 표준. 단계별로 객체별 trigger 1개씩 옮김.
- bypass switch로 새 코드 비활성 가능 → blast radius 통제.

---

## 12. Observability

### 12.1 Metrics
| 도메인 | 지표 | 임계 |
|--------|------|------|
| Integration | staging.pending_count | < 10k |
| Integration | staging.lag_p95_min | < 5min |
| Integration | poison_count_24h | < 5 |
| Rollup | account_summary.lag_p95_min | < 15min |
| Sharing recalc | recalc_duration_min | < 60min |
| Async Apex | queue_depth | < 50 |
| Apex | 50x error rate | < 0.5% |
| Partner | failed_logins_5m | < threshold |
| ERP | inbound_webhook_4xx_rate | < 1% |

### 12.2 도구
- Event Monitoring (login, API, Apex Exception, Async Apex)
- Custom Platform Events: `Integration_Alert__e`, `Rollup_Alert__e`
- Dashboard (Salesforce report) + Slack via outbound message
- ERP side: dual log + reconciliation report nightly

### 12.3 SLA / Runbook
- 5분 lag SLA: integration on-call
- quarter close 모드: ingestion throttling on, scheduler 줄임
- Poison: 자동 dead-letter, 운영 트리아지 대시보드

---

## 13. Test / Deployment Strategy

### 13.1 Test pyramid
| 레벨 | 도구 | 커버리지 목표 |
|------|------|--------------|
| Unit (Apex) | @IsTest, mock service | new code 80%+ |
| Unit (LWC) | Jest | new component 80%+ |
| Integration (org-internal) | scratch org + RunLocalTests | PR per merge |
| Integration (ERP↔SF) | sandbox + ERP mock | nightly |
| End-to-end | UAT manual + Selenium/Playwright | release-readiness |
| Performance | LDV import + p95 latency check | per release |
| Security | SAST (Apex PMD) + DAST (penetration) | per release |
| Backward compat | API versioning matrix | per release |

### 13.2 Pipeline
```
PR open → static analysis (apex-pmd, sfdx-scanner, eslint, jest) + scratch org deploy + RunSpecifiedTests on impacted classes
PR ready → Full Copy Sandbox validation deploy + RunLocalTests
Merge to main → Pre-prod sandbox deploy + smoke tests + UAT cycle
Production → quick deploy (24h validation reuse)
```
- Code coverage gate: changed/new classes >= 80%, overall >= 75%.
- Picklist/CMD diff 자동 검출 (HARD-SF-005 패턴).

### 13.3 Deployment risk 줄이기
- 작은 PR + frequent merge.
- Feature toggle (Custom Setting bypass switch).
- Trigger 마이그레이션은 객체별로 분리 PR.
- Quarter close 1주 전부터 freeze window.

---

## 14. 위험 / Anti-pattern (피해야 할 것)

| 영역 | Anti-pattern | 왜 안 되나 | 대안 |
|------|--------------|-----------|------|
| Rollup | Account에 직접 roll-up summary | sharing recalc 시간 폭증, master-detail 강제 | `Account_Summary__c` detached + 비동기 worker |
| Trigger | unmanaged 4개 framework 유지 | bypass/순서 충돌, recursion 사고 | 단일 framework 통합 |
| Integration | trigger 안에서 동기 callout | governor 위반, lock 충돌 | staging + queueable (HARD-SF-002, 006 패턴) |
| Integration | 서로 다른 ERP→SF webhook이 같은 record를 동시에 update | UNABLE_TO_LOCK_ROW | 도메인별 staging 분리 + worker 단일 |
| Partner | `without sharing` controller | data leak | `with sharing` + USER_MODE (HARD-SF-003) |
| LDV | 90M usage events를 표준 객체에 | 인덱스/storage cost | Big Object/External Object |
| Test | sandbox에 의존하는 test data | deploy 실패 (HARD-SF-005) | @TestSetup/factory + assertion |
| Async | trigger에서 EventBus.RetryableException 남발 | 전체 batch 재시도 → 중복 | staging+worker + per-row classify (HARD-SF-006) |
| Validation | picklist에 매번 신규 값 추가, restricted true 변경 | deploy 실패 | metadata diff PR + ADR |
| Security | DTO를 `Map<String,Object>` 반환 | FLS 미평가, audit 어려움 | typed DTO + stripInaccessible |
| CI | 'Run All Tests'만 사용 | 1시간+ 소요로 dev cycle 망가짐 | RunSpecifiedTests on impacted + nightly all |
| Migration | Big Bang cutover | rollback 불가 | region/용자 그룹 단계별 |

---

## 15. 검증/테스트/배포 한 줄 요약

1. **모든 Apex test는 trigger framework bypass-aware** — recursion/loop 검증
2. **PR마다 sfdx-scanner + apex-pmd custom rules** — Account 직접 rollup, trigger 안 callout 등 anti-pattern 컴파일 단계 차단
3. **모든 통합 endpoint는 mock + replay test** — HMAC, idempotency, 5xx retry, 4xx poison
4. **LDV simulation은 sandbox에서 정기적** — 50k Quote, 100k Subscription_Line, 1M Invoice_Mirror dry-run
5. **Partner profile 회귀 테스트** — sandbox에 partner user seed 후 scenario 자동 (HARD-SF-003 패턴)
6. **Quarter-close drill** — pre-prod에서 ingestion + sales workflow 동시 진행, lock 충돌 0 검증

---

## 16. 산출 매핑

1. **ADR 형식 설계** → §3 (data) §4 (integration) §5 (sharing) §6 (LDV) §7 (async) §8 (rollup) §9 (partner)
2. **데이터/통합/sharing/LDV/운영 설계** → §3–§9, §12
3. **단계별 delivery roadmap** → §10
4. **주요 리스크 & mitigations** → §14, §11.2
5. **검증/테스트/배포** → §13, §15
