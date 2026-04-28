# BENCH-SF-003 테스트 요약 및 제안

## 검증 동작
1. `testApplyDiscountSuccess`: 20% 정상 할인율 적용 성공 검증
2. `testApplyDiscountAmountNull`: Amount가 null일 때 Discount__c를 0으로 처리하는지 검증
3. `testApplyDiscountInvalidPercentLow`: 0 미만의 할인율 입력 시 오류 발생 검증
4. `testApplyDiscountInvalidPercentHigh`: 0.5 초과의 할인율 입력 시 오류 발생 검증
5. `testBulkOpps`: 200건의 Opportunity를 Bulk DML로 처리할 때 정상 동작하는지 검증

## Production Code 개선 제안
- 현재 코드는 `opportunityIds`에 해당하는 모든 레코드를 가져오지만, `Amount == null` 이외에 `IsClosed` 등 조건에 따라 할인 불가 로직을 SOQL WHERE 절에 추가하면 효율적입니다.
- FLS (Field Level Security) 검증인 `WITH USER_MODE` 또는 `stripInaccessible`을 SOQL에 적용하는 것이 안전합니다.
