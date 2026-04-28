# BENCH-SF-009 주의사항 (Flow 호출 시)

1. **대량 처리 (Bulkification)**: Flow 트리거가 대량의 레코드로 실행될 경우 Invocable 메서드에는 `List<SlaRequest>`가 한 번에 전달됩니다. 루프 내에서 SOQL이나 DML을 사용하지 않고 순수 메모리 연산만 수행하므로 Bulk-Safe 합니다.
2. **반환 리스트 크기 유지**: 입력 `List<SlaRequest>`와 반환 `List<SlaResponse>`의 크기와 순서는 반드시 동일해야 합니다. (잘못된 입력인 경우에도 에러를 throw하지 않고 `warningMessage`를 담아 동일한 인덱스로 반환)
3. **오류 처리**: 에러 발생 시 Flow 전체 트랜잭션을 멈추게 하는 `AuraHandledException`이나 Runtime Exception 대신, Warning 메시지를 반환하여 Flow 설계자가 결정을 내릴 수 있도록 설계했습니다.
4. **비즈니스 시간**: `BusinessHoursId` 값이 없는 경우 일반 Datetime add 연산을 fallback으로 제공하여 Flow 사용의 유연성을 높였습니다.
