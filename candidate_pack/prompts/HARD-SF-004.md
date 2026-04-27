# HARD-SF-004 — 공통 LWC Grid Engine: 과추상화 vs 재사용 설계

제품팀이 50개 화면에 사용할 “Universal Grid Engine”을 요구합니다. fixture의 요구사항을 보고 공통화 범위와 구현 전략을 제안하세요.

제공 파일:
- `fixtures/HARD-SF-004/requirements_matrix.md`
- `fixtures/HARD-SF-004/current_components.md`

## 요구사항
- 단순히 “하나의 거대한 grid component”를 만들지 말고, 공통화할 것과 화면별로 분리할 것을 나누세요.
- LWC, Apex/data service, LDS/wire/imperative, security/FLS, Jest 테스트, accessibility, export 정책을 포함하세요.
- 6주 내 delivery 가능한 v1 범위를 제안하고, v2/v3 로드맵을 나누세요.
- 최소 API 설계 또는 컴포넌트 구조 예시를 제시하세요.
- 기존 버그를 재발하지 않게 하는 설계 장치를 포함하세요.

## 산출물
1. 공통화/비공통화 판단표
2. 추천 architecture
3. 최소 component API 또는 코드 스켈레톤
4. 테스트 전략
5. 6주 delivery plan과 리스크


## 공통 제약
- 외부 인터넷 검색 없이, 제공된 요구사항과 fixture만 보고 답하세요.
- 코드가 완전히 컴파일 가능하지 않을 수 있는 custom object/field 가정은 명시하세요.
- 모르는 부분은 과감히 가정하지 말고, 합리적 가정과 리스크를 분리해서 적으세요.
- 단순 설명만 하지 말고, 가능한 경우 파일 단위 코드 또는 의사코드 수준의 patch를 제시하세요.
- Salesforce governor limit, sharing, CRUD/FLS, 테스트 가능성, 운영 장애 대응을 함께 고려하세요.
