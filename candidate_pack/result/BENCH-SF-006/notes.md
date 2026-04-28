# BENCH-SF-006 Jest Test 설계 설명

1. **Wire Mocking**: `@salesforce/sfdx-lwc-jest` 패키지의 `createApexTestWireAdapter`를 사용하여 Apex 호출을 가로채고 mock 데이터를 주입했습니다.
2. **DOM Cleanup**: `afterEach` 훅을 사용해 매 테스트가 끝난 후 `document.body`를 정리하여 다른 테스트 시나리오에 영향을 주지 않도록 격리(isolation)했습니다.
3. **Reactivity 처리**: 비동기로 동작하는 LWC의 DOM 업데이트 시점을 기다리기 위해 `flushPromises()`를 호출한 뒤 assert를 수행했습니다.
4. **시나리오 검증**: 정상 데이터 존재 시 표 렌더링, 빈 데이터 시 `.empty` 렌더링, 에러 발생 시 `.error` 노출을 검증하여 조건부 렌더링 로직을 완벽하게 커버했습니다.
