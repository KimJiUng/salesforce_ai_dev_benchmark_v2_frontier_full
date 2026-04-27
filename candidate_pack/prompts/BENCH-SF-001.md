# BENCH-SF-001 — Apex Trigger/Handler 생성

아래 요구사항을 만족하는 Apex trigger, handler/service class, Apex test class를 작성하세요.

## 업무 요구사항
Case가 insert 또는 update될 때 다음 조건을 만족하면 후속 조치를 수행합니다.

- `Status = 'Escalated'`
- `Priority = 'High'`
- insert에서는 조건을 만족하는 모든 Case를 처리합니다.
- update에서는 `Status`가 이전 값에서 `Escalated`로 변경된 경우만 처리합니다.
- 조건을 만족하는 Case의 `AccountId`가 있으면 해당 Account의 `Last_Escalated_Case_Date__c`를 오늘 날짜로 업데이트합니다.
- 조건을 만족하는 Case마다 담당자에게 Task를 1건 생성합니다.
  - Subject: `Follow up escalated case`
  - WhatId: Case Id
  - OwnerId: Case OwnerId
  - ActivityDate: 오늘 날짜 + 1일
- bulk insert/update 200건에서도 governor limit에 안전해야 합니다.
- Trigger 본문은 얇게 유지하고, 로직은 handler/service class에 분리하세요.
- 테스트에서는 insert, update 전이, 조건 미충족, bulk 케이스를 검증하세요.

## 산출물 형식
1. Trigger 코드
2. Handler/service class 코드
3. Test class 코드
4. 설계상 주의한 점 5줄 이내
