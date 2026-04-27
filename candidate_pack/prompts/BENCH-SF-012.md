# BENCH-SF-012 — LWC GraphQL Wire Adapter 사용 판단/구현

Account Record Page에서 현재 Account와 관련 Contact 목록을 한 번에 조회하는 LWC를 설계하세요. GraphQL wire adapter 사용을 검토합니다.

## 요구사항
- `recordId`를 변수로 받아 Account Name, Industry, Contacts(Name, Email)을 표시합니다.
- `lightning/graphql` 사용 예시를 작성하세요.
- variables, data parsing, error 처리, refresh 전략을 포함하세요.
- 페이지네이션 또는 contacts limit을 고려하세요.
- object/field security 관점에서 주의할 점을 설명하세요.
- Mobile Offline이 필수인 경우 어떤 선택을 해야 하는지 설명하세요.
- GraphQL wire adapter 대신 UI API wire adapter나 Apex를 선택해야 할 상황도 비교하세요.
- Jest 테스트 전략을 제시하세요.

## 산출물 형식
1. LWC JS/HTML 핵심 코드
2. GraphQL query와 variables
3. error/loading/refresh 처리
4. 대안 비교와 선택 기준
5. Jest 테스트 전략
