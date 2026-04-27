# EXPERT-SF-001 — Enterprise quote-to-cash Salesforce architecture

상위 모델 변별용 Expert 과제입니다. 단순 객체 나열이 아니라, 실제 구현 가능한 Salesforce architecture를 설계하세요.

제공 파일:
- `fixtures/EXPERT-SF-001/business_context.md`
- `fixtures/EXPERT-SF-001/incident_and_risk_notes.md`

## 요구사항
- Salesforce/ERP 책임 경계를 명확히 나누세요.
- 핵심 데이터 모델, integration pattern, sharing model, LDV strategy, async/locking strategy를 포함하세요.
- Account rollup 요구를 어떤 것은 실시간, 어떤 것은 비동기/외부 집계로 처리할지 분류하세요.
- Partner Experience Cloud 보안 모델을 설명하세요.
- Phase 1/2/3 delivery roadmap, migration strategy, observability, test/deployment strategy를 제안하세요.
- 위험한 선택지와 피해야 할 anti-pattern을 명시하세요.

## 산출물
1. Architecture decision record 형식의 설계안
2. 데이터/통합/sharing/LDV/운영 설계
3. 단계별 delivery roadmap
4. 주요 리스크와 mitigations
5. 검증/테스트/배포 전략


## 공통 제약
- 외부 인터넷 검색 없이, 제공된 요구사항과 fixture만 보고 답하세요.
- 코드가 완전히 컴파일 가능하지 않을 수 있는 custom object/field 가정은 명시하세요.
- 모르는 부분은 과감히 가정하지 말고, 합리적 가정과 리스크를 분리해서 적으세요.
- 단순 설명만 하지 말고, 가능한 경우 파일 단위 코드 또는 의사코드 수준의 patch를 제시하세요.
- Salesforce governor limit, sharing, CRUD/FLS, 테스트 가능성, 운영 장애 대응을 함께 고려하세요.
