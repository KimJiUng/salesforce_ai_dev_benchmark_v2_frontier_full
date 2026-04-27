# Frontier Mode Design Notes

v2는 상위 모델 비교용입니다. Core만으로는 상위 모델들이 80~90점대에 몰릴 가능성이 높으므로 Hard/Expert에 다음 변별 요소를 넣었습니다.

## Hard Mode 변별 요소
- LDV와 row lock을 동시에 고려해야 하는 batch/trigger 재설계
- timeout 후 commit 가능성을 고려한 idempotent integration
- Experience Cloud + Files + FLS + dynamic SOQL 보안 리뷰
- 과추상화 리스크가 있는 LWC 공통 컴포넌트 설계
- 배포 실패 로그에서 test data/metadata/async/Mixed DML 분리
- Platform Event 고부하 consumer의 poison message/backpressure 처리
- 날짜/통화/rounding/idempotency가 섞인 billing 로직
- Flow invocable의 order-preserving bulk contract

## Expert Mode 변별 요소
- 요구사항 모순과 책임 경계 설정
- Legacy org 안정화 roadmap
- Package-based development 전환 전략
- AI-generated code review 능력
- Mobile Offline과 GraphQL/LDS의 선택 판단

## 의도한 난이도
- Core: 중급 Salesforce 개발자 또는 일반 상위 코딩 모델 검증
- Hard: Salesforce senior developer 변별
- Expert: Salesforce architect 사고력 변별
