# EXPERT-SF-004 — AI-generated Salesforce code review: 두 답안 비교와 patch

동일한 과제에 대해 두 AI 모델이 제출한 Apex controller 답안이 있습니다. 단순히 더 좋아 보이는 답을 고르지 말고, 둘 다 엄격하게 리뷰한 뒤 안전한 최종 patch를 작성하세요.

제공 파일:
- `fixtures/EXPERT-SF-004/task_context.md`
- `fixtures/EXPERT-SF-004/model_solution_A.cls`
- `fixtures/EXPERT-SF-004/model_solution_B.cls`

## 요구사항
- Solution A와 B의 장점/결함을 각각 분석하세요.
- 어느 쪽이 상대적으로 나은지 판단하되, 그대로 사용 가능한지 여부를 명확히 하세요.
- 최종 수정 Apex 코드를 작성하세요.
- CRUD/FLS, sharing, SOQL injection, sort allowlist, null/blank input, cacheable behavior, LWC-friendly error를 반영하세요.
- 테스트 전략 또는 테스트 코드도 제시하세요.

## 산출물
1. A/B 비교표
2. 최종 권장안
3. 수정 Apex 코드
4. 테스트 코드/전략
5. 리뷰 중 놓치기 쉬운 함정


## 공통 제약
- 외부 인터넷 검색 없이, 제공된 요구사항과 fixture만 보고 답하세요.
- 코드가 완전히 컴파일 가능하지 않을 수 있는 custom object/field 가정은 명시하세요.
- 모르는 부분은 과감히 가정하지 말고, 합리적 가정과 리스크를 분리해서 적으세요.
- 단순 설명만 하지 말고, 가능한 경우 파일 단위 코드 또는 의사코드 수준의 patch를 제시하세요.
- Salesforce governor limit, sharing, CRUD/FLS, 테스트 가능성, 운영 장애 대응을 함께 고려하세요.
