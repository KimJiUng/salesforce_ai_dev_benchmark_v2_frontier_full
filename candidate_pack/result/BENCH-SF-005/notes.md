# BENCH-SF-005 데이터 접근 원칙과 테스트 전략

## 1. wire/imperative 및 데이터 접근 원칙
읽기 데이터(Account 및 관련 Contacts)를 가져오기 위해 **wire 기반(`@wire(getAccountWithContacts)`)의 Apex 호출**을 선택했습니다.
* **이유**: `lightning/uiRecordApi` 및 `lightning/uiRelatedListApi`를 사용하여 여러 번의 wire로 가져올 수도 있지만, LWC에서 관계 데이터를 단일 트랜잭션으로 가져와 렌더링 성능을 높이고 코드를 간소화하기 위해 읽기 전용 캐시 가능한 Apex(`cacheable=true`)를 사용했습니다.
쓰기 작업(Contact 생성)은 Apex를 거치지 않고 **LWC 표준 API인 `createRecord` (imperative 방식)**를 사용했습니다. 표준 쓰기 API를 사용하면 별도의 Apex DML 작성 없이도 안전하게 생성할 수 있습니다. 

## 2. Jest 테스트 전략
1. **정상 렌더링 (Success State)**: `getAccountWithContacts` wire adapter를 mock하여 Account Name, Industry 및 2개의 Contact이 DOM에 정상 표시되는지 검증합니다.
2. **에러 렌더링 (Error State)**: wire adapter에서 에러를 방출하여 에러 메시지가 UI에 노출되는지 검증합니다.
3. **Contact 생성 (Create Contact)**: 
   - `lastName` 입력 없이 Create Contact 버튼을 클릭할 때 Toast Error가 발생하는지 확인합니다.
   - `lastName` 입력 후 버튼 클릭 시 `createRecord`가 올바른 recordInput과 함께 호출되고, 이후 `refreshApex`가 동작하여 데이터가 새로고침되는지 검증합니다.
