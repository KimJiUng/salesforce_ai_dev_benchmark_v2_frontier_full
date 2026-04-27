# HARD-SF-007 — Subscription Proration: 날짜·rounding·통화·idempotency

## 0. 가정 (Assumptions)

- `Subscription__c`/`Invoice_Line__c` 스키마는 fixture(`schema_notes.md`)에 명시. multi-currency가 활성화된 org를 가정 (`CurrencyIsoCode` 필드 존재). 비활성 org에서도 코드는 try-set으로 호환.
- `Invoice_Line__c.External_Key__c`가 `Unique` + `External Id`로 설정됨 (fixture에 명시).
- billing period는 caller가 정확히 `[periodStart, periodEnd)` 의미로 전달. `periodEnd == periodStart`는 0일 period로 비결제.

## 1. 기존 코드의 결함

| # | 위치 | 문제 |
|---|------|------|
| F1 | `(s.Monthly_Price__c / 30) * days` | "always 30" — 28/29/30/31일 차이 무시. 윤년(Feb 29) 오류 |
| F2 | `daysBetween(periodStart, periodEnd)` 단일 사용 | period가 월을 가로지를 때 calendar month별 분할 안 함 |
| F3 | `End_Date__c` 무시 | active 기간/period 교집합 계산 누락 |
| F4 | `End_Date__c` null 처리 없음 | open-ended subscription 미지원 |
| F5 | `CurrencyIsoCode = UserInfo.getDefaultCurrency()` | Subscription의 `CurrencyIsoCode` 무시, 운영자 default로 덮어씀 — multi-currency 의미 깨짐 |
| F6 | `setScale(2)` (rounding mode 미지정) | 기본 HALF_EVEN(banker's rounding) — 비즈니스 룰 HALF_UP 위배 |
| F7 | `Decimal amount = (price/30)*days` 중간 결과 정밀도 | 30 분모 + days 정수 계산이 잘려나가 다음 단계 오차. `divide(daysInMonth, 10)`처럼 명시적 scale 필요 |
| F8 | `insert lines` 무조건 | 재실행하면 동일 (sub, period)에 대해 중복 line 생성 — `External_Key__c` upsert 미사용 |
| F9 | `External_Key__c` 자체 미설정 | unique 제약을 무시 |
| F10 | `Invoice_Line__c.Period_Start__c`/`Period_End__c` 미설정 | 결제 라인의 기간이 누락됨 (boundary, 보고 불가) |
| F11 | input validation 없음 | period_start > period_end, null subs, monthly null 등에 NPE/이상 동작 |
| F12 | sharing/USER_MODE 누락 (`public class`만 선언) | 권한 우회 위험 |
| F13 | governor: `subs` re-select 없음 | caller가 부분 필드만 들고 오면 NPE |
| F14 | partial success 처리 없음 | 일부 line이 validation rule 위반이면 transaction 전체 실패 |

## 2. 수정 코드

### 2.1 `SubscriptionProrationService.cls`
[같은 디렉터리의 `SubscriptionProrationService.cls` 파일 참조 — 본 SOLUTION과 함께 제출]

핵심 로직 요약:
```text
foreach Subscription s:
  active_start = s.Start_Date__c
  active_end_exclusive = (s.End_Date__c == null) ? 9999-12-31 : End_Date__c + 1 day
  a = max(active_start, periodStart)
  b = min(active_end_exclusive, periodEnd)
  if a >= b: skip (no overlap)
  cursor = a
  total = 0
  while cursor < b:
    monthStart = first day of cursor.month
    daysInMonth = Date.daysInMonth(cursor.year, cursor.month)
    nextMonth = monthStart + 1 month
    segEnd = min(nextMonth, b)
    segDays = cursor.daysBetween(segEnd)        // exclusive end
    segAmount = (Monthly / daysInMonth at scale 10) * segDays
    total += segAmount
    cursor = segEnd
  amount = total.setScale(2, HALF_UP)
upsert by External_Key__c partial-success
```

### 2.2 `SubscriptionProrationServiceTest.cls`
[같은 디렉터리의 `SubscriptionProrationServiceTest.cls` 파일 참조]

테스트 시나리오:
1. fixture의 4가지 example (Jan 전체 / Jan 16-31 부분 / Feb 2024 전체 / Feb 15-29 부분)
2. 월 분할 (Jan 25 ~ Feb 7) — leap year Feb의 29일 분모 검증
3. 비교집합 (활성-period 무중첩) → row 미생성
4. End_Date__c null (open-ended)
5. **Idempotency**: 재실행 시 line 중복 X
6. Rerun 시 price 변경 → in-place update
7. Bulk 200건 → SOQL 1, DML 1
8. multi-currency 보존
9. period_start > period_end → IllegalArgumentException

## 3. 날짜 / Rounding / Idempotency 설명

### 3.1 날짜 모델
- 모든 구간은 **반-닫힘 [start, end)**. `End_Date__c`(inclusive) → `End_Date__c + 1 day` (exclusive)로 변환하여 모든 산술을 통일.
- 구간 교집합: `[max(a1,a2), min(b1,b2))`. `b1 <= a1` 이면 빈 구간.
- 월 경계: `cursor`를 매 segment마다 `monthStart.addMonths(1)`로 점프. **윤년/2월/30·31일 모두 `Date.daysInMonth(year, month)`로 자동 계산** — fixture example3/4 통과.

### 3.2 Rounding
- 중간 계산: `Decimal.divide(daysInMonth, 10)` — scale 10으로 충분한 정밀도. 
- 최종: `setScale(2, System.RoundingMode.HALF_UP)` — billing rule 명시.
- 중요: `(Monthly / daysInMonth) * segDays`를 두 단계 곱으로 처리하면 누적오차 발생. **scale 10 분할 후 곱셈 → 마지막에 한 번 setScale**으로 오차 최소화.
- multi-segment 합산도 `total += segAmount` (각 segAmount는 unrounded). 마지막 한 번만 round → 월 경계 segment 합산 시 ±0.01 절단 오차 방지.

### 3.3 Idempotency
- `External_Key__c = "{subId}:{YYYY-MM-DD periodStart}:{YYYY-MM-DD periodEnd}"`
- `Database.upsert(lines, Invoice_Line__c.External_Key__c, false)`
  - **장점 1**: 같은 (sub, period) 재실행 → update (no new row).
  - **장점 2**: price/active 변경 후 재실행 → in-place update (line.Amount__c 갱신).
  - **장점 3**: partial-success로 일부 line의 validation rule 위반이 다른 line 영향 없음.
- ISO date format(`yyyy-MM-dd`)을 GMT 기반 formatGmt로 — locale 의존 제거.
- key가 결정적(deterministic)이라 외부에서 PR 검증/검색 가능.

### 3.4 partial success vs allOrNone
- **partial-success 채택**: 결제 라인 200개 중 1개 실패가 199개 결제를 막는 게 더 큰 사고. 운영자가 실패 row를 SaveResult/`Last_Error__c` 같은 필드로 추적/재시도.
- 단점: 부분 성공이라 financial reconciliation 시 "expected vs actual" 점검 필요 → invocation별 ledger 권장(아래 §4).

## 4. 개선 여지가 있는 metadata 제안

| 항목 | 제안 | 이유 |
|------|------|------|
| `Invoice_Line__c.Status__c` (Picklist: New/Posted/Voided) | 추가 | 회계 cycle 명확화, void(취소)도 line update로 흔적 남기기 |
| `Invoice_Line__c.Run_Id__c` (Text, External Id) | 추가 | 한 invocation에서 만든 line group을 묶어 ledger/감사 |
| `Invoice_Line__c.Calc_Version__c` (Number) | 추가 | proration 알고리즘 버전 — 향후 룰 변경 시 history 보존 |
| `Subscription__c.Billing_Cycle__c` (Picklist: Monthly/Quarterly/Annual) | 추가 | 월 외 다른 cycle 확장 시 service에서 분기 |
| `Custom Setting Proration_Setting__c` | 추가 | rounding mode/scale, default daysInMonth(=30 fallback) 등 운영 토글 가능 |
| `Invoice_Line__c.Subscription__c` validation rule | 추가 | `CurrencyIsoCode`가 Subscription과 같아야 함 (양식의 cross-field check) |
| `Invoice_Line__c.External_Key__c.length` | 80자 이상 권장 | subId(18) + ':' + 10 + ':' + 10 = 40자 — 안전 |
| Field-level help text | 추가 | run book/감사관 친화 |
| Field history tracking on `Amount__c` | enable | rerun 시 변동 추적 |

## 5. 운영/품질 체크리스트

- [ ] `External_Key__c` Unique enforced — duplicate prevention DB 레벨
- [ ] 모든 SOQL `WITH USER_MODE` (sharing/CRUD/FLS)
- [ ] `with sharing` 명시
- [ ] partial-success 결과 logging hook (오너십: BillingOps)
- [ ] bulk 200 SOQL=1, DML=1 (governor 안전)
- [ ] HALF_UP rounding billing rule 일치
- [ ] open-ended subscription (`End_Date__c == null`) 처리
- [ ] non-overlap → row 0개 (zero-amount 회계 라인 방지)
- [ ] multi-currency `CurrencyIsoCode` Subscription 보존
- [ ] 재실행 안전 (idempotent upsert)
- [ ] 입력 검증 (period_start > period_end → exception)
- [ ] 테스트 8+ 케이스 (4 example + cross-month + no-overlap + open-ended + idempotency + bulk)

## 6. 알려진 한계 / 향후 과제

- **Mid-period price change**: 현재는 `Monthly_Price__c` "현재 값"만 사용. price history(SCD-2)를 고려하려면 별 객체(`Subscription_Price_History__c`)와 segment마다 적용 단가 lookup 필요 (v2).
- **Quarterly/Annual billing cycle**: 본 서비스는 monthly 기준. cycle이 다르면 daysInMonth → daysInPeriod로 재정의.
- **Tax/discount**: invoice line이 amount만 표기. tax/discount는 별 line type 또는 추가 필드 필요.
- **Time zones**: 모든 Date를 GMT 기반으로 처리 — Subscription의 사용자가 다른 TZ면 약간 어긋날 수 있어 합의 필요.
- **CurrencyIsoCode 환산**: multi-currency org에서 corporate currency 환산은 별도. 본 서비스는 subscription 통화 그대로 보관.
