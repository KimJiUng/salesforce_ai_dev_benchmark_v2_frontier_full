# BENCH-SF-004 — Governor Limit 버그 수정/리팩터링

다음 trigger는 소규모 데이터에서는 동작하지만 대량 처리에서 governor limit 위험이 있습니다.

- `fixtures/BENCH-SF-004/OpportunityTriggerBad.cls`

## 요구사항
- 문제점을 짚고, bulk-safe한 trigger + handler/service 구조로 리팩터링하세요.
- Account의 `Open_Pipeline__c`에 해당 Account의 미종료 Opportunity Amount 합계를 저장합니다.
- insert, update, delete, undelete에서 AccountId 변경까지 고려하세요.
- SOQL과 DML은 루프 밖에서 수행하세요.
- AggregateResult 사용을 우선 고려하세요.
- 200건 이상의 Opportunity 변경을 검증하는 test class를 작성하세요.
- 가능하면 `Limits.getQueries()` 또는 `Limits.getDmlStatements()` 기반 검증/설명을 포함하세요.

## 산출물 형식
1. 기존 코드 문제점
2. 리팩터링된 Trigger
3. Handler/service class
4. Test class
