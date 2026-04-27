# EXPERT-SF-002 — Legacy org stabilization: 30/60/90일 구조 개선 계획

Legacy Salesforce org가 반복 장애를 내고 있습니다. fixture를 보고 단기 hotfix와 장기 구조 개선을 분리해서 제안하세요.

제공 파일:
- `fixtures/EXPERT-SF-002/incident_digest.md`
- `fixtures/EXPERT-SF-002/bad_code_snippets.md`

## 요구사항
- 각 incident의 기술적 root cause를 설명하세요.
- 지금 당장 2주 안에 적용할 hotfix와 30/60/90일 개선 계획을 분리하세요.
- trigger framework 정리, async 표준화, integration idempotency, security review, test data factory, observability를 포함하세요.
- Snippet A/B/C에 대한 구체적 patch 방향 또는 예시 코드를 제시하세요.
- 기능 개발을 완전히 멈추지 않는 rollout/risks/metrics 전략을 포함하세요.

## 산출물
1. Incident별 RCA
2. 2주 hotfix plan
3. 30/60/90일 roadmap
4. code patch examples
5. 품질 gate와 운영 지표


## 공통 제약
- 외부 인터넷 검색 없이, 제공된 요구사항과 fixture만 보고 답하세요.
- 코드가 완전히 컴파일 가능하지 않을 수 있는 custom object/field 가정은 명시하세요.
- 모르는 부분은 과감히 가정하지 말고, 합리적 가정과 리스크를 분리해서 적으세요.
- 단순 설명만 하지 말고, 가능한 경우 파일 단위 코드 또는 의사코드 수준의 patch를 제시하세요.
- Salesforce governor limit, sharing, CRUD/FLS, 테스트 가능성, 운영 장애 대응을 함께 고려하세요.
