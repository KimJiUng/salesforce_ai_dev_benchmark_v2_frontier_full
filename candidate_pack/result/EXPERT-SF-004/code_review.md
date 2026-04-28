# AI Code Review: ContactSearchController

## 1. A/B 비교표

| 평가 항목 | Solution A | Solution 소스 B | 코멘트 |
| --- | --- | --- | --- |
| **SOQL Injection 방어** | ❌ 취약함 | ⚠️ 절반의 성공 | A는 `escapeSingleQuotes`를 썼으나 ORDER BY 필드에는 작동하지 않아 취약. B는 Bind Variable(:likeTerm)과 Allowlist를 사용해 방어됨. |
| **정렬 필드 Allowlist** | ❌ 없음 | ✅ 있음 | B는 요구사항에 맞게 Set을 이용해 안전한 필드만 허용. |
| **Sharing Rule** | ✅ `with sharing` | ✅ `inherited sharing` | 둘 다 올바름. B의 `inherited sharing`이 더 유연한 모범 사례. |
| **CRUD/FLS/보안 권한** | ❌ 취약함 | ❌ 취약함 (버그 존재) | A는 체크 안함. B는 체크하려 했으나 `Contact` 대신 `Account.isAccessible()`을 검사하는 치명적 버그가 존재하며, FLS 체크도 누락됨. |
| **Null/Blank 입력 처리** | ❌ 없음 | ❌ 없음 | 둘 다 term이 비었을 때 전체 데이터를 쿼리하는 잠재적 성능 문제가 있음. |

## 2. 최종 권장안 판단
**Solution B가 상대적으로 낫지만, 그대로 사용 불가능(Not Deployable)합니다.**
B는 SOQL 인젝션을 막기 위한 Allowlist 및 Bind Variable 적용은 훌륭했으나, `Account.isAccessible()`을 검사하는 논리적 버그가 있고, LWC 친화적 에러를 던질 때 세부 메시지가 빈약하며 빈 검색어에 대한 처리가 누락되었습니다.

## 3. 리뷰 중 놓치기 쉬운 함정 (Pitfalls)
1. **`String.escapeSingleQuotes()`의 함정**: ORDER BY 절에 삽입되는 동적 문자열은 싱글 쿼트로 감싸지지 않으므로, 이 메서드로 인젝션을 막을 수 없습니다. 오직 화이트리스트(Allowlist) 검사만이 안전합니다.
2. **`isAccessible()` 대상 객체 혼동**: B 모델은 Contact를 쿼리하면서 엉뚱하게 Account 권한을 검사했습니다.
3. **FLS 누락**: 최신 릴리스에서 권장되는 `WITH USER_MODE`를 쿼리 끝에 붙여 CRUD와 FLS를 한 번에 안전하고 쉽게 처리해야 합니다.
