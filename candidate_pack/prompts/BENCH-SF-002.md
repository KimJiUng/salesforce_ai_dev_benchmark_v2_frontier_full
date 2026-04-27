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
