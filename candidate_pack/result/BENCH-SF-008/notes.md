# BENCH-SF-008 LDV 설계 고려사항

1. **Selectivity (선택성)**: `Status != 'Completed'` 대신 표준 인덱스 필드인 `IsClosed = false`를 활용하여 SOQL 쿼리 성능을 최적화했습니다. 백만 건의 Task 중 Open 상태 비율이 낮다면 매우 효율적입니다.
2. **Cross-object Filtering**: `Owner.IsActive = false` 조건은 성능에 영향을 줄 수 있으나, 선행 조건인 `IsClosed = false`가 충분히 선택적이라면 데이터베이스 레벨에서 문제없이 필터링됩니다.
3. **부분 실패 허용**: `Database.update(..., false)`를 사용하여 1개의 Task가 Lock 걸리거나 Validation Rule에 걸리더라도 나머지 레코드는 성공적으로 업데이트되도록 처리했습니다.
4. **테스트 환경 제약**: Inactive 유저를 강제로 만들고 Task를 연결하는 과정에서 `Mixed DML Exception`이 발생할 수 있으므로, 테스트 코드에서 `System.runAs` 블록을 활용하여 안전하게 데이터를 준비했습니다.
