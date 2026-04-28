# BENCH-SF-004 개선 및 주의점

1. **기존 코드 문제점**: Trigger 내의 루프(for 루프) 안에서 SOQL 쿼리와 DML(update)이 실행되고 있어 대량 레코드 처리 시 SOQL/DML 100/150 limit을 초과하는 Governor Limit 버그가 있었습니다.
2. **리팩터링된 아키텍처**:
   - Trigger 본문에서는 로직을 제거하고 AccountId Set만 수집하도록 했습니다.
   - Insert, Update(AccountId, Amount, IsClosed 변경 시), Delete, Undelete 모든 전이를 지원합니다.
   - `updateAccountOpenPipeline` 메서드에서 AggregateResult를 사용하여 데이터를 집계하므로 bulk-safe 합니다.
   - 대상 Account의 Open_Pipeline__c를 우선 0으로 초기화한 뒤 집계된 값만 덮어씌워 0건인 Account도 정확히 0으로 세팅되게 했습니다.
   - 테스트 클래스에 Limits.getQueries()를 활용한 안전성 검증을 포함했습니다.
