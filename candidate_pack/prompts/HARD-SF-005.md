# HARD-SF-005 — 복합 배포 실패 로그 RCA와 수정 계획

Full Copy Sandbox validation deployment가 실패했습니다. fixture를 보고 root cause analysis와 수정 계획을 작성하세요.

제공 파일:
- `fixtures/HARD-SF-005/deployment_errors_hard.txt`
- `fixtures/HARD-SF-005/source_snippets.md`

## 요구사항
- 단순히 에러 메시지를 번역하지 말고, 어떤 실패가 metadata dependency/test data/test isolation/async timing/security 문제인지 분류하세요.
- 어떤 순서로 수정해야 재검증 cycle을 줄일 수 있는지 제안하세요.
- 각 실패별 구체적인 Apex test patch 또는 metadata fix를 작성하세요.
- coverage를 75% 이상으로 올리는 단기 patch와 장기 품질 개선을 구분하세요.
- target org 차이(picklist/custom metadata/template file)를 배포 파이프라인에서 어떻게 검출할지 제안하세요.

## 산출물
1. 실패 원인 분류표
2. 수정 우선순위
3. 주요 test patch 예시
4. metadata/deployment pipeline 개선안
5. 재검증 체크리스트


## 공통 제약
- 외부 인터넷 검색 없이, 제공된 요구사항과 fixture만 보고 답하세요.
- 코드가 완전히 컴파일 가능하지 않을 수 있는 custom object/field 가정은 명시하세요.
- 모르는 부분은 과감히 가정하지 말고, 합리적 가정과 리스크를 분리해서 적으세요.
- 단순 설명만 하지 말고, 가능한 경우 파일 단위 코드 또는 의사코드 수준의 patch를 제시하세요.
- Salesforce governor limit, sharing, CRUD/FLS, 테스트 가능성, 운영 장애 대응을 함께 고려하세요.
