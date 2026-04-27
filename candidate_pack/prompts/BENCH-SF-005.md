# BENCH-SF-005 — LWC + Apex: Account Contact Panel 설계/구현

Account Record Page에 배치할 LWC `accountContactPanel`을 구현한다고 가정하세요.

## 요구사항
- `recordId`로 현재 Account를 받습니다.
- Account의 Name, Industry와 하위 Contact 목록(Name, Email, Phone)을 표시합니다.
- 읽기 데이터는 가능한 한 wire 기반으로 가져오세요.
- 사용자가 버튼을 눌러 Contact를 생성할 수 있어야 합니다.
  - FirstName, LastName, Email 입력
  - 생성 후 목록 새로고침
- loading, empty, error 상태를 UI에 반영하세요.
- Apex가 필요하다고 판단하면 controller 코드를 함께 작성하되, LWC 데이터 접근 원칙을 설명하세요.
- Jest 테스트 시나리오 3개 이상을 작성하세요.

## 산출물 형식
1. `accountContactPanel.html`
2. `accountContactPanel.js`
3. 필요한 Apex controller
4. Jest 테스트 또는 테스트 전략
5. wire/imperative 선택 이유
