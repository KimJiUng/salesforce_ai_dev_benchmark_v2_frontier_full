# BENCH-SF-009 — Flow에서 호출할 Invocable Apex 작성

Flow에서 Case SLA를 계산하기 위해 Invocable Apex를 호출하려고 합니다.

## 요구사항
- 입력: Case Id, Priority, CreatedDate, BusinessHours Id(optional)
- 출력: Case Id, target response datetime, target resolution datetime, warning message(optional)
- Priority가 High이면 response 2시간, resolution 8시간
- Priority가 Medium이면 response 4시간, resolution 24시간
- 그 외는 response 8시간, resolution 48시간
- BusinessHours Id가 있으면 BusinessHours.add를 사용하고, 없으면 단순 datetime add로 계산하세요.
- Flow에서 대량 record를 넘겨도 안전해야 합니다.
- 입력/출력 wrapper class를 사용하세요.
- null/잘못된 입력을 안전하게 처리하세요.
- 테스트 코드를 작성하세요.

## 산출물 형식
1. Invocable Apex class
2. Test class
3. Flow에서 사용할 때의 주의사항 5줄 이내
