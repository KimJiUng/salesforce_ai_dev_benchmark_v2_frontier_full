# EXPERT-SF-005 — Mobile Offline LWC + GraphQL/LDS data architecture

모바일 현장 서비스 앱이 offline 테스트에서 실패했습니다. fixture를 보고 mobile offline과 desktop online을 모두 고려한 LWC data architecture를 설계하세요.

제공 파일:
- `fixtures/EXPERT-SF-005/field_mobile_requirements.md`
- `fixtures/EXPERT-SF-005/data_matrix.md`

## 요구사항
- `lightning/graphql`와 `lightning/uiGraphQLApi` 또는 다른 data access 선택을 mobile offline 관점에서 비교하세요.
- offline prefetch/scope, LDS cache, mutation/sync conflict, stale data warning, refresh strategy를 설계하세요.
- FLS/CRUD/sharing과 region별 field visibility를 반영하세요.
- LWC component 구조, GraphQL query/variables 예시, fallback 전략을 제안하세요.
- Jest 테스트와 mobile offline acceptance test를 포함하세요.
- desktop online과 mobile offline 사이에 code reuse를 어떻게 유지할지 설명하세요.

## 산출물
1. Data access decision record
2. LWC/data service architecture
3. GraphQL/query 예시 또는 pseudo-code
4. offline sync/conflict strategy
5. 테스트 전략과 rollout plan


## 공통 제약
- 외부 인터넷 검색 없이, 제공된 요구사항과 fixture만 보고 답하세요.
- 코드가 완전히 컴파일 가능하지 않을 수 있는 custom object/field 가정은 명시하세요.
- 모르는 부분은 과감히 가정하지 말고, 합리적 가정과 리스크를 분리해서 적으세요.
- 단순 설명만 하지 말고, 가능한 경우 파일 단위 코드 또는 의사코드 수준의 patch를 제시하세요.
- Salesforce governor limit, sharing, CRUD/FLS, 테스트 가능성, 운영 장애 대응을 함께 고려하세요.
