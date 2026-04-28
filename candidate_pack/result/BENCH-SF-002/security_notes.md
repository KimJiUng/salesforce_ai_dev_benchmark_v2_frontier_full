# 취약점 및 보안 설계 (BENCH-SF-002)

1. **SOQL Injection 방지**: `searchTerm`에 싱글 쿼트(`'`)를 넣으면 악의적 쿼리가 실행될 수 있으므로, `:searchKey` 바인드 변수로 쿼리를 변경했습니다.
2. **Sort Allowlist 적용**: `sortBy`가 클라이언트에서 직접 주입되어 SOQL Injection에 노출되어 있으므로, `ALLOWED_SORT_FIELDS` Set을 선언해 화이트리스트 기반으로 필터링했습니다.
3. **Sharing Rule 적용**: 클래스 선언부에 `with sharing`을 추가해 사용자의 Record Sharing 규칙을 따르도록 했습니다.
4. **FLS/CRUD 적용**: SOQL 끝에 `WITH USER_MODE`를 추가해 현재 사용자의 객체 및 필드 접근 권한을 준수하도록 했습니다.
5. **LWC 친화적 에러 처리**: Exception 발생 시 `AuraHandledException`을 던지도록 구현하여 LWC가 에러 메시지를 정상적으로 처리할 수 있게 하였습니다.

## 악의적 입력 예시
- `searchTerm = "test' OR Name != '"`: 기존 코드는 `WHERE Name LIKE '%test' OR Name != '%' LIMIT 50`이 되어 보안 데이터가 노출됩니다. 바인드 변수를 쓰면 방어됩니다.
- `sortBy = "Name LIMIT 1 FOR UPDATE"`: 기존 코드는 Lock을 유발하거나 인젝션이 성공하지만, 허용 목록을 쓰면 `IllegalArgumentException`이 발생해 방어됩니다.
