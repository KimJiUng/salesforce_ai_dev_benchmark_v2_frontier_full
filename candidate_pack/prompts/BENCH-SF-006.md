# BENCH-SF-006 — LWC Jest 테스트 작성

다음 LWC 컴포넌트에 대한 Jest 테스트를 작성하세요.

- `fixtures/BENCH-SF-006/opportunityTable/opportunityTable.js`
- `fixtures/BENCH-SF-006/opportunityTable/opportunityTable.html`
- Apex: `fixtures/BENCH-SF-006/opportunityTable/OpportunityTableController.cls`

## 요구사항
- Apex wire adapter를 mock 처리하세요.
- 데이터가 있을 때 `lightning-datatable`에 row가 전달되는지 검증하세요.
- 빈 배열일 때 empty 메시지를 검증하세요.
- error 발생 시 error 메시지를 검증하세요.
- 각 테스트 후 DOM cleanup을 수행하세요.
- Promise/rerender timing 처리를 포함하세요.
- 필요하면 mock data JSON도 작성하세요.

## 산출물 형식
1. `opportunityTable.test.js`
2. 필요한 mock data JSON
3. 테스트 설계 설명 5줄 이내
