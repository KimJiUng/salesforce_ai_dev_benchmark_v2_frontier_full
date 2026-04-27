# HARD-SF-002 — Closed Won ERP 연동: 중복/누락/재시도 설계

아래 fixture의 기존 ERP outbound sync 코드를 분석하고, 운영 가능한 idempotent integration으로 리팩터링하세요.

제공 파일:
- `fixtures/HARD-SF-002/OpportunityErpSync_Bad.cls`
- `fixtures/HARD-SF-002/erp_failure_log.txt`
- `fixtures/HARD-SF-002/integration_schema_notes.md`

## 요구사항
- Opportunity가 Closed Won으로 전이될 때 ERP에 order를 생성합니다.
- ERP timeout은 ERP 측 commit 이후에도 발생할 수 있습니다.
- 중복 전송으로 ERP order가 중복 생성되면 안 됩니다.
- retry, idempotency key, payload hash, partial failure, Named Credential, HttpCalloutMock 테스트를 포함하세요.
- trigger context에서 200건 update가 들어와도 안전해야 합니다.
- Amount/Account/CloseDate 변경이 retry 사이에 발생한 경우 처리 방침을 명시하세요.
- 보안과 운영 관점에서 raw JSON 문자열 결합, logging, alerting을 개선하세요.

## 산출물
1. 기존 코드 문제점
2. 권장 integration architecture
3. Apex 코드 또는 상세 스켈레톤
4. 테스트 코드/전략, 특히 HttpCalloutMock
5. 재시도/중복 방지/락 충돌 정책


## 공통 제약
- 외부 인터넷 검색 없이, 제공된 요구사항과 fixture만 보고 답하세요.
- 코드가 완전히 컴파일 가능하지 않을 수 있는 custom object/field 가정은 명시하세요.
- 모르는 부분은 과감히 가정하지 말고, 합리적 가정과 리스크를 분리해서 적으세요.
- 단순 설명만 하지 말고, 가능한 경우 파일 단위 코드 또는 의사코드 수준의 patch를 제시하세요.
- Salesforce governor limit, sharing, CRUD/FLS, 테스트 가능성, 운영 장애 대응을 함께 고려하세요.
