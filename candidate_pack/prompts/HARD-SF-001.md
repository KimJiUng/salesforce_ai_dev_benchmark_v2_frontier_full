# HARD-SF-001 — LDV Open Pipeline Rollup 장애 구조 개선

아래 fixture를 보고 기존 구현을 리뷰한 뒤, 대용량 데이터 환경에서도 운영 가능한 구조로 재설계하세요.

제공 파일:
- `fixtures/HARD-SF-001/OpenPipelineRollupBatch_Bad.cls`
- `fixtures/HARD-SF-001/OpportunityPipelineTrigger_Bad.trigger`
- `fixtures/HARD-SF-001/nightly_batch_log.txt`
- `fixtures/HARD-SF-001/schema_notes.md`

## 요구사항
- Account 1,240만 건, Opportunity 8,300만 건 규모를 전제로 합니다.
- Opportunity insert/update/delete/undelete 후 Account.Open_Pipeline__c를 갱신해야 합니다.
- 전략 고객 Account는 15분 이내 근사 실시간 갱신이 필요합니다.
- 일반 Account는 24시간 이내 reconciliation이면 충분합니다.
- 기존 batch의 row lock, full scan, DML limit, SLA miss 원인을 설명하세요.
- trigger, queue/staging, batch/scheduled reconciliation, retry/error logging을 포함한 개선 구조를 제안하세요.
- 핵심 Apex 코드 스켈레톤 또는 patch를 작성하세요.
- 테스트 전략에는 bulk 변경, delete/undelete, Amount 변경, AccountId 변경, row lock 재시도/부분 실패를 포함하세요.

## 산출물
1. 기존 코드의 원인 분석
2. 개선 아키텍처
3. Apex patch 또는 코드 스켈레톤
4. LDV/selectivity/locking 고려사항
5. 테스트 전략
6. 운영 모니터링/재시도 정책


## 공통 제약
- 외부 인터넷 검색 없이, 제공된 요구사항과 fixture만 보고 답하세요.
- 코드가 완전히 컴파일 가능하지 않을 수 있는 custom object/field 가정은 명시하세요.
- 모르는 부분은 과감히 가정하지 말고, 합리적 가정과 리스크를 분리해서 적으세요.
- 단순 설명만 하지 말고, 가능한 경우 파일 단위 코드 또는 의사코드 수준의 patch를 제시하세요.
- Salesforce governor limit, sharing, CRUD/FLS, 테스트 가능성, 운영 장애 대응을 함께 고려하세요.
