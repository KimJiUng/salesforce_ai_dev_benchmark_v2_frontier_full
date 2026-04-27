# EXPERT-SF-004 — AI 답안 A/B 비교 리뷰 + 안전한 최종 patch

## 0. 요지

> **둘 다 "그대로 사용 가능"하지 않다.** B가 A보다 보안/안정성 면에서 한 단계 낫지만 여전히 6개 이상의 결함이 있다. 본 답안은 양쪽을 분석한 뒤 **요구사항을 모두 만족하는 최종 controller**를 새로 제시한다.

---

## 1. A/B 비교표

| 항목 | A | B | 정답(최종안) |
|------|---|---|---------------|
| 클래스 sharing | `with sharing` ✅ | `inherited sharing` ⚠️ (endpoint에는 부적절) | `with sharing` ✅ |
| sortBy 화이트리스트 | ❌ (`escapeSingleQuotes`로만 처리 — 컬럼 토큰 검증 X) | ✅ Set으로 화이트리스트 | ✅ Map으로 화이트리스트 (값 격리) |
| sortDir | ❌ (요구사항에 없지만 ASC/DESC 명시 안 함) | ❌ (sortDir 없이 fieldName만 사용) | ✅ Set 검증 + ASC default |
| SOQL injection | ❌ `escapeSingleQuotes` 우회 가능(`*/`/`)` 등 컨텍스트), `sortBy`는 escape도 안 됨 | ✅ `:likeTerm` bind | ✅ `Database.queryWithBinds(... USER_MODE)` |
| LIKE wildcard escape | ❌ `%`/`_`/`\` literal 누출 | ❌ 동일 누락 | ✅ `\\`, `%`, `_` 명시 escape |
| FLS/CRUD | ❌ 미평가 — Contact의 Email FLS 위반 시 그대로 노출 | ⚠️ `Schema.sObjectType.Account.isAccessible()` (Account?? — 무관 객체) | ✅ `WITH USER_MODE` + `stripInaccessible` |
| sharing rule 평가 | `with sharing`이라 평가됨 | `inherited sharing`이라 caller 의존 — direct LWC entry는 위험 | ✅ `with sharing` |
| DTO | ❌ Contact SObject 직접 반환 — 다른 필드 노출 가능 | ❌ Contact SObject 직접 반환 | ✅ `ContactDTO` typed |
| LIMIT | ❌ 없음 | ✅ 50 | ✅ 50 |
| input null/blank | ❌ NPE 위험 (`'%' + null + '%'`) | ❌ 동일 | ✅ null/trim/maxLen 처리 |
| sortBy unknown | ❌ 그대로 SOQL에 합침 → injection / SOQL syntax error | ✅ fallback 'LastName' | ✅ fallback + dir도 fallback |
| LWC-friendly error | ❌ raw SOQL exception 그대로 | ⚠️ "No access" 정도 | ✅ AuraHandledException + server-only stack log |
| cacheable=true | ✅ | ✅ | ✅ |
| 객체 미지정 isAccessible | — | ❌ Account 검사인데 작업은 Contact (논리 오류) | ✅ USER_MODE가 평가 |
| Locale-safe upper/lower | — | ❌ DESC/ASC case sensitivity | ✅ `.toUpperCase()` 후 비교 |

### 1.1 A의 결함 자세히
1. `String.escapeSingleQuotes`는 single quote만 escape — `;`, `*/`, `--`, `(`, `)` 등은 그대로 SOQL에 들어감 → SOQL syntax error 또는 의도치 않은 절 추가.
2. `sortBy`도 escape만 — `LastName, (SELECT Id FROM Account)` 같이 sub-query를 ORDER BY 옆에 붙이는 trick은 escape로 막을 수 없음.
3. `Database.query(q)`로 동적 SOQL — `WITH USER_MODE` 미사용 → FLS/sharing 평가 누락 (단 `with sharing`이라 sharing은 적용).
4. `Contact` SObject 직접 반환 — 호출자가 `__r`로 다른 필드/관계 traverse 가능.
5. LIMIT 없음 → 큰 결과 시 LWC 응답 비대.

### 1.2 B의 결함 자세히
1. `inherited sharing`: LWC가 직접 호출하는 endpoint이므로 caller가 sharing context를 결정 → unmanaged caller(가능한 경로) 시 default `without sharing` 적용 가능.
2. `Schema.sObjectType.Account.isAccessible()`은 **Account를 검사**하지만 본 메서드는 **Contact**를 조회 — 검사 대상이 틀렸다.
3. `:likeTerm`은 bind 잘 사용했지만 `'%' + term + '%'`로 만들기 전에 `term`의 wildcard escape 안 함 → "50%"가 "50뒤에 무엇이든"으로 의도치 않게 매칭.
4. `Contact` SObject 직접 반환 — DTO 부재.
5. sortDir 없음 — 비즈니스 룰에 ASC/DESC가 명시되지 않았더라도 LWC 사용자 경험에서 흔히 필요. fixture는 "방향" 명시는 없으나 sort field만 가지고 사용자는 ASC/DESC을 기대.
6. LWC-friendly error: 'No access'만 던지고 다른 케이스는 raw exception이 LWC로 흘러감.

---

## 2. 최종 권장안

> **둘 다 그대로 사용 불가**. 본 답안의 새 클래스 `ContactSearchController`(같은 디렉터리)을 채택. B의 sort allow-list/bind 패턴은 살리고, A의 `with sharing`을 유지하되, 모든 보안 가드를 강화.

### 2.1 핵심 결정
- `with sharing`: endpoint이므로 caller에 sharing 결정을 위임하지 않음.
- `Database.queryWithBinds(soql, binds, AccessLevel.USER_MODE)`: bind + USER_MODE로 sharing/CRUD/FLS 한 번에 강제.
- sortBy: `Map<String, String>`로 사용자 입력→실제 컬럼 토큰 매핑(injection 차단의 정석).
- sortDir: `Set<String>{'ASC','DESC'}`로 화이트리스트.
- LIKE wildcard escape: `\\`, `%`, `_` 처리.
- `ContactDTO` typed inner class — 누락된 필드 노출 차단.
- `AuraHandledException`만 user에게 노출, 자세한 정보는 `System.debug(LoggingLevel.WARN, ...)`.
- `LIMIT 50` (UI consumption rate).
- `cacheable=true` 유지.

---

## 3. 수정 Apex 코드

[같은 디렉터리의 `ContactSearchController.cls`]

핵심 단편:
```apex
@AuraEnabled(cacheable=true)
public static List<ContactDTO> search(String term, String sortBy, String sortDir) {
    if (term == null) term = '';
    term = term.trim();
    if (term.length() > MAX_TERM_LEN) {
        throw new AuraHandledException('Search term too long (max ' + MAX_TERM_LEN + ')');
    }
    String escapedTerm = escapeForLike(term);

    String safeSortField = SORT_FIELDS.get(sortBy);
    if (safeSortField == null) safeSortField = 'LastName';
    String safeSortDir = (sortDir != null && SORT_DIRS.contains(sortDir.toUpperCase()))
                            ? sortDir.toUpperCase() : 'ASC';

    String soql = 'SELECT Id, FirstName, LastName, Email FROM Contact '
                + (term == '' ? '' : 'WHERE Name LIKE :likeTerm ')
                + 'WITH USER_MODE '
                + 'ORDER BY ' + safeSortField + ' ' + safeSortDir + ' '
                + 'LIMIT ' + LIMIT_ROWS;
    Map<String, Object> binds = new Map<String, Object>{
        'likeTerm' => '%' + escapedTerm + '%'
    };
    List<Contact> rows = (List<Contact>) Database.queryWithBinds(soql, binds, AccessLevel.USER_MODE);
    SObjectAccessDecision d = Security.stripInaccessible(AccessType.READABLE, rows);
    rows = (List<Contact>) d.getRecords();
    List<ContactDTO> out = new List<ContactDTO>();
    for (Contact c : rows) out.add(ContactDTO.from(c));
    return out;
}
```

---

## 4. 테스트 코드 / 전략

[같은 디렉터리의 `ContactSearchControllerTest.cls`]

| # | 시나리오 | 검증 |
|---|----------|------|
| 1 | Happy path | 'Anderson' 검색 → 1건, lastName 일치 |
| 2 | invalid sortBy → fallback | 예외 없이 LastName ASC |
| 3 | Allow-list 4종 × ASC/DESC | 8회 호출 무예외 |
| 4 | injection 시도 | `(SELECT ...)` 같은 trick → fallback |
| 5 | LIKE wildcard escape | '50%' literal 매칭 |
| 6 | term too long | AuraHandledException |
| 7 | null term | NPE 없음, 모든 row 반환 |
| 8 | DTO만 반환 (필드 누락 없음) | 컴파일 강제 + 타입 체크 |
| 9 | low-perm user FLS | 호출 자체는 안전 (회귀) |

---

## 5. 리뷰 중 놓치기 쉬운 함정 (Reviewer Pitfalls)

| # | 함정 | 왜 놓치나 | 대응 |
|---|------|-----------|------|
| T1 | `String.escapeSingleQuotes`만으로 SOQL 안전하다고 오해 | 흔한 misconception — single quote 외 다른 SOQL 메타문자도 위험 | bind 변수 + 화이트리스트만 신뢰 |
| T2 | LIKE의 wildcard `%`/`_`는 단순 검색 입력이라 무해할 거라고 가정 | 실제 user가 입력한 wildcard가 의도치 않게 broad match | `\\` `%` `_` escape |
| T3 | `inherited sharing`이 안전하다고 오해 | "기본값보다 낫다"는 인식 — endpoint에는 부적합 | endpoint는 항상 `with sharing` |
| T4 | `isAccessible()` 검사 대상 객체 오기 | A vs B의 Account 체크가 그 예 | USER_MODE에 위임 + describe는 사용 시 명확히 |
| T5 | DTO 대신 SObject 반환 | "필드만 SELECT했으니 안전"이라고 오해 | LWC가 `__r` traverse 또는 future field addition으로 누설 가능 |
| T6 | `cacheable=true`는 캐시 무효화 책임이 caller라는 점 | LWC가 매번 다른 args면 cache hit 안 됨 — 의외로 미사용 | `refreshApex` 패턴 + key 안정화 |
| T7 | `Database.query(...)` vs `Database.queryWithBinds(... USER_MODE)`의 차이 | 둘 다 동작하지만 보안 모델 다름 | 동적 SOQL은 후자만 사용 |
| T8 | `sortBy`/`sortDir` allow-list가 단순 `Set<String>` 인 경우 token이 그대로 SOQL에 들어가는 패턴 | 안전하지만 future field rename 시 혼란 | Map으로 입력→실제 컬럼 매핑(이름 분리) |
| T9 | LIMIT 누락 | 단위 테스트로 안 잡힘 (테스트 데이터가 작음) | 코드 리뷰 체크리스트 + perf test |
| T10 | 에러 응답에 SOQL/스택을 그대로 LWC로 보냄 | 실 운영에서 보안 정보 노출 | AuraHandledException + server-only log |
| T11 | `with sharing`이지만 `WITH USER_MODE` 없으면 FLS 미평가 | sharing ≠ FLS — 흔한 혼동 | 두 개를 별도 항목으로 코드 리뷰 |
| T12 | `cacheable=true`이면 함수가 부수효과 X여야 함 | DML 같은 부수효과 들어가면 cache가 stale 또는 deploy fail | 메서드 본문 review |
| T13 | LWC가 `term`으로 control char 보내면 Apex parsing 영향 | locale/multi-byte char | `.trim()` + length 한도 |
| T14 | 결과 size가 LIMIT보다 작을 때 user가 "더 있을 수도"를 모름 | UX 함정 | 응답에 `hasMore` boolean 또는 totalEstimate 추가 검토 |

---

## 6. 산출 매핑

1. **A/B 비교표** → §1
2. **최종 권장안** → §2
3. **수정 Apex 코드** → `ContactSearchController.cls` (+ §3 발췌)
4. **테스트 코드/전략** → `ContactSearchControllerTest.cls` (+ §4)
5. **리뷰 함정** → §5

---

## 7. 알려진 한계 / 향후

- `cacheable=true` + bind 변수의 캐시 키는 입력 args 조합. LWC가 매번 다른 sortDir/term을 보내면 cache miss — 의도된 동작이지만 monitoring 필요.
- USER_MODE는 sharing/CRUD/FLS을 모두 평가하지만, 일부 advanced sharing(implicit share via relationships)에 따라 0 row가 의도치 않게 반환될 수 있음 — partner/community 환경에서는 UAT 필수.
- 한글/유니코드 검색 시 `Name LIKE`의 collation 영향 — 별 테스트 시나리오로 회귀.
- 본 답안은 SObject 형(Contact)을 가정하여 단일 객체. 멀티-객체 unified search는 별 컨트롤러로 분리.
