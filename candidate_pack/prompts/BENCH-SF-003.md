# BENCH-SF-003 — Apex Test Class 작성

다음 Apex service class에 대한 고품질 test class를 작성하세요.

- `fixtures/BENCH-SF-003/OpportunityDiscountService.cls`

## 요구사항
- `seeAllData=false`를 전제로 테스트 데이터를 직접 생성하세요.
- `@testSetup` 사용 여부를 판단하고, 사용한다면 이유를 반영하세요.
- 정상 할인 적용, percent 경계값, 잘못된 percent, 빈 입력, Amount null, bulk 200건을 검증하세요.
- 테스트가 실제 동작을 검증하도록 `System.assert`, `Assert` 등을 명확히 사용하세요.
- governor limit에 안전한지 테스트 또는 설명에 반영하세요.
- custom field `Opportunity.Discount__c`는 이미 org에 있다고 가정합니다.

## 산출물 형식
1. Test class 코드
2. 각 테스트 메서드가 검증하는 동작 요약
3. 추가로 개선하면 좋은 production code 포인트가 있다면 3줄 이내로 제안
