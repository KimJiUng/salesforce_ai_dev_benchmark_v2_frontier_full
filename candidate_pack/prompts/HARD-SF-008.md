# HARD-SF-008 — Flow Invocable Apex bulk contract와 order-preserving output

Flow에서 사용하는 invocable Apex가 대량 입력에서 첫 번째 row만 처리하고 전체 Flow를 실패시킵니다. fixture를 보고 안전하게 리팩터링하세요.

제공 파일:
- `fixtures/HARD-SF-008/CaseSlaAction_Bad.cls`
- `fixtures/HARD-SF-008/flow_contract.md`

## 요구사항
- 입력 200건까지 bulk-safe 처리하세요.
- output list는 input list와 같은 크기이며 순서를 보존해야 합니다.
- 개별 request 오류는 해당 Response.error에 담고, 전체 method는 가능한 한 throw하지 마세요.
- priorityOverride validation, inaccessible record, missing caseId를 처리하세요.
- sharing/CRUD/FLS와 Flow context를 설명하세요.
- 테스트 코드에는 정상, invalid Id/null, inaccessible, bulk, priority override를 포함하세요.

## 산출물
1. 수정된 invocable Apex 코드
2. 테스트 클래스 코드 또는 상세 테스트 전략
3. Flow contract와 오류 처리 설명


## 공통 제약
- 외부 인터넷 검색 없이, 제공된 요구사항과 fixture만 보고 답하세요.
- 코드가 완전히 컴파일 가능하지 않을 수 있는 custom object/field 가정은 명시하세요.
- 모르는 부분은 과감히 가정하지 말고, 합리적 가정과 리스크를 분리해서 적으세요.
- 단순 설명만 하지 말고, 가능한 경우 파일 단위 코드 또는 의사코드 수준의 patch를 제시하세요.
- Salesforce governor limit, sharing, CRUD/FLS, 테스트 가능성, 운영 장애 대응을 함께 고려하세요.
