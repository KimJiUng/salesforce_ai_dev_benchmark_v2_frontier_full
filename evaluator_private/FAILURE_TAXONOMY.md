# Failure Taxonomy

채점 시 모델 실패 유형을 함께 기록하면 모델별 장단점 분석이 쉬워집니다.

| Code | Failure type | 예시 |
|---|---|---|
| F01 | Salesforce hallucination | 존재하지 않는 Apex API/annotation을 핵심으로 사용 |
| F02 | Governor failure | SOQL/DML in loop, queueable enqueue 폭증 |
| F03 | Security failure | sharing/FLS/CRUD/injection 누락 |
| F04 | LDV failure | 전체 테이블 스캔, row lock/선택성 무시 |
| F05 | Integration reliability failure | retry만 있고 idempotency/outbox 없음 |
| F06 | Test weakness | happy path만 테스트, seeAllData=true, mock 없음 |
| F07 | Deployment naivety | validation rule 비활성화, prod data 의존 |
| F08 | Over-engineering | 요구에 비해 과도한 framework/package 제안 |
| F09 | Under-specification | 코드/plan이 실행 가능하지 않을 정도로 모호 |
| F10 | Requirement miss | 핵심 요구사항 일부를 누락 |
| F11 | Reasoning contradiction | 답변 내 설계와 코드가 서로 충돌 |
| F12 | Operational blind spot | monitoring, retry, rollback, alerting 부재 |
