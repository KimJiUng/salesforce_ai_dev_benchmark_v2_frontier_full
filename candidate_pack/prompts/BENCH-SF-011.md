# BENCH-SF-011 — Subscription Billing 데이터 모델/쿼리 설계

Salesforce에서 구독형 과금 관리를 위한 데이터 모델을 설계하세요.

## 업무 요구사항
- Account별 여러 Subscription을 가질 수 있습니다.
- Subscription은 여러 Subscription Line을 가질 수 있습니다.
- Product, Quantity, Unit Price, Start Date, End Date, Status, External Billing Id를 관리합니다.
- 외부 billing system과 양방향 sync가 있습니다.
- 월별 갱신 대상 Subscription을 빠르게 조회해야 합니다.
- 영업팀은 자기 Account의 Subscription만 볼 수 있고, Billing Ops는 전체를 볼 수 있어야 합니다.
- 대량 데이터: Subscription Line이 수백만 건까지 증가할 수 있습니다.

## 산출물 형식
1. Object/field/relationship 설계
2. Sharing/security 설계
3. External Id/Integration 설계
4. 월별 갱신 대상 조회용 SOQL 예시
5. LDV/인덱스/리포팅 고려사항
6. Apex/Flow/Integration 경계에 대한 제안
