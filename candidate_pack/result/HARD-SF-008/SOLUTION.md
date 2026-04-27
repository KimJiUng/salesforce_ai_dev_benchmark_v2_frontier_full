# HARD-SF-008 — Flow Invocable Apex Bulk Contract & Order-Preserving Output

## 0. 요지 (TL;DR)

Bad 코드의 핵심 결함: **`requests[0]`만 처리**하고 결과 1건만 반환하여 Flow contract(input N → output N, 순서 보존)를 위배. 또 SOQL이 loop는 아니지만 valid 검증 없이 `Database.query` → throw가 발생하면 전체 batch가 실패. 본 답안은 (1) 결과 list를 input 인덱스만큼 미리 만들어 순서 보존, (2) row별 검증 + 단일 SOQL 벌크 fetch, (3) row 단위 error 격리 패턴으로 재구성.

---

## 1. 가정 (Assumptions)

| # | 가정 | 리스크 |
|---|------|--------|
| A1 | Case.Priority picklist는 'High','Medium','Low' (옵션으로 'Critical' 등 더 있을 수 있음) | 'Critical' 같은 신규 값은 default(Low)로 분기됨 — 운영 합의 필요 |
| A2 | BusinessHours가 org에 default 1개 존재 (`IsDefault=true`) | seed org에는 없을 수 있어 fallback wall-clock 계산 |
| A3 | Flow는 같은 invocation에서 최대 200건 — 실제 한 invocation의 row size는 Flow 설정에 따름 | 1k/2k까지 허용되는 케이스에서도 동작하도록 governor 안전 |
| A4 | `priorityOverride`는 string blank 허용 (Flow에서 condition 없이 흘려보낼 수 있음) | trim 후 빈 문자열도 blank로 취급 |
| A5 | Case sharing은 standard 모델 + 본 호출 user의 sharing 적용 | sharing rule로 일부 row가 안 보일 수 있음 → 'not found' 에러로 응답 |

---

## 2. Bad 코드 결함 정리

| # | 결함 | 영향 |
|---|------|------|
| B1 | `Request r = requests[0]` | 첫 row만 처리, 나머지 모두 무시 → output 크기 mismatch → Flow가 전체 실패 |
| B2 | SOQL `WHERE Id = :r.caseId` 단건 | bulk 시 governor 안전이 깨짐 (Flow가 1k 호출하면 SOQL 1k) — 본 코드는 1건만 처리하므로 우연히 안 터질 뿐 |
| B3 | `Case c = [SELECT ...]` 결과 0건 | `QueryException: List has no rows` — 전체 batch throw |
| B4 | `r.priorityOverride` 미사용 | flow_contract 위반 |
| B5 | `priority`/입력 검증 부재 | invalid input → uncaught exception |
| B6 | sharing/USER_MODE 누락 | 권한 우회 위험 |
| B7 | `out.dueAt = System.now() + ...` | rule은 `CreatedDate + N business hours`인데 now() 사용 |
| B8 | `business hours` 계산 안 함 | wall-clock 기준 |
| B9 | DML 없음은 OK이지만 명시 안 됨 | flow_contract에 명시 |

---

## 3. 핵심 설계 패턴

### 3.1 Order-preserving output
```text
out = []
for i in 0..requests.size: out.append(new Response with caseId echo)
... validate per i; collect valid (i, caseId)
single SOQL: Map<Id,Case> byId
for i in valid: out[i].dueAt = compute(byId.get(id))
```
- output은 **항상 input과 같은 크기**, **인덱스 = input 인덱스**.
- 정상 row는 `error == null && dueAt != null`, 실패 row는 `error != null && dueAt == null`.

### 3.2 Per-row error isolation
- `priorityOverride invalid`, `caseId null`, `wrong sObject`, `not found / inaccessible`는 모두 **`Response.error`**에 메시지를 넣고 진행. 메서드 자체는 throw하지 않음 (단, `requests` 자체가 null이면 빈 list 반환).
- SOQL `QueryException` 같은 catastrophic은 모든 valid row에 동일 메시지 마킹 후 반환 (전체 throw 회피).

### 3.3 Bulk-safe
- SOQL 2회: BusinessHours default(캐시) 1회 + Case fetch 1회 (`WHERE Id IN :ids`).
- DML 0회 (flow_contract 명시).
- 200건 처리 시 한도 내.

### 3.4 Sharing/CRUD/FLS
- 클래스: `with sharing` (Flow는 invoking user 컨텍스트로 실행).
- SOQL: `WITH USER_MODE` — sharing + CRUD + FLS 한 번에 강제. 권한 없는 필드는 `null`. record 자체가 안 보이면 `byId.get`이 null → "Case not found or inaccessible" 에러.
- Picklist allow-list로 SOQL injection/잘못된 값 차단.

---

## 4. 코드

### 4.1 `CaseSlaAction.cls` — 메인 invocable
[같은 디렉터리의 `CaseSlaAction.cls`]

핵심 포인트:
- `out`을 input size만큼 미리 채우고 caseId echo. invalid row만 error 채우고 valid index만 SOQL 대상에 등록.
- `effectivePriority(override, casePriority)`로 override 우선, 없으면 case의 priority. 둘 다 unsupported면 'Low'.
- `BusinessHoursHelper.addBusinessHours` 호출 시 `try/catch`로 row 단위 격리.

### 4.2 `BusinessHoursHelper.cls` — BH 캐시 + fallback
[같은 디렉터리의 `BusinessHoursHelper.cls`]

- `IsDefault=true`인 BusinessHours를 한 번 SELECT하여 클래스 변수에 캐시.
- 없으면 wall-clock fallback (테스트/seed org 호환).

### 4.3 `CaseSlaActionTest.cls` — 시나리오 매트릭스
[같은 디렉터리의 `CaseSlaActionTest.cls`]

| # | 시나리오 | 무엇을 검증 |
|---|----------|-------------|
| 1 | High Case happy | dueAt not null, error null |
| 2 | priorityOverride=Medium overrides Low | override 적용 |
| 3 | priorityOverride='Urgent' | row error, dueAt null |
| 4 | caseId=null | 'caseId is required' |
| 5 | caseId가 Account Id | 'caseId must reference a Case' |
| 6 | 존재하지 않는 Case Id | 'Case not found or inaccessible' |
| 7 | bulk 200 + 일부 invalid | output size=200, valid row 정상, invalid row error, **순서 보존** |
| 8 | blank override → case priority 사용 | dueAt not null |
| 9 | empty input | empty list |
| 10 | null input | empty list |

---

## 5. Flow Contract 설명

### 5.1 입출력 contract
```
Input: List<Request>{ caseId, priorityOverride? }   (max 200)
Output: List<Response>{ caseId, dueAt, error }
Constraint: output.size() == input.size()
            output[i].caseId == input[i].caseId (echo, even if null)
            valid row → error=null, dueAt != null
            invalid row → error="...", dueAt=null
```
Flow 빌더는 **for each invocable response를 input 인덱스로 매핑**한다. 따라서 순서 보존이 깨지면 사용자가 잘못된 case에 잘못된 dueAt을 매핑.

### 5.2 오류 처리 모델
- **부분 성공 우선**: 200건 중 1건 실패가 199건을 막지 않는다.
- Flow 측에서는 각 response의 `error`를 읽어 분기 — invalid는 별도 path(예: 알림/사용자 에러 메시지)로 라우팅.
- 메서드 자체는 throw하지 않으므로 Flow의 'Fault Connector'는 트리거되지 않음. → 운영 안정성 향상.
- 단, `requests == null` 같이 Flow framework 자체가 보내지 않는 비정상 입력만 빈 list로 fallback.

### 5.3 sharing / FLS / DML
- **sharing**: `with sharing` — Flow의 caller(주로 User context) sharing 적용. system context가 필요한 케이스(예: Process Builder 자동화)는 별도 wrapper.
- **FLS**: `WITH USER_MODE`로 SOQL에서 강제. invoking user가 `Case.Priority`/`CreatedDate`에 접근권 없으면 'Insufficient field access' 에러로 모든 valid row 마킹.
- **DML**: 본 메서드는 DML 0건. flow_contract 명시.
- **Audit/Logging**: 운영 hook은 별 service로 분리 권장 (예: `Case_Sla_Calc__e` Platform Event publish).

---

## 6. 알려진 한계 / 향후 과제

- **BusinessHours 매핑**: 단일 default BH만 사용. 실제 운영에서는 record type/region별 BH가 다를 수 있음 → Custom Metadata `Sla_Setting__mdt`로 (recordType → BH map) 외부화 필요.
- **Holiday calendar**: BusinessHours에 Holiday 객체가 연결되어 있어야 정확. 본 답안은 BusinessHours 표준 동작에 위임.
- **Multi-language**: error message는 영어 하드코딩 — translation workbench 필요 시 별 wrapper.
- **Audit**: row level 결과를 저장하지 않음 — Flow가 stamp하거나 별 invocable로 분리.
- **`Case.Priority`가 picklist에 'Critical' 등 추가**되면 본 코드는 Low로 fallback. 운영 변경 시 `ALLOWED` 갱신 + Custom Metadata 외부화 검토.

---

## 7. 산출 매핑

1. **수정된 invocable Apex 코드** → `CaseSlaAction.cls`, `BusinessHoursHelper.cls`
2. **테스트 클래스 코드 / 전략** → `CaseSlaActionTest.cls` + §4.3
3. **Flow contract / 오류 처리 설명** → §5
