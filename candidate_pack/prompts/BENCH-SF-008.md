# BENCH-SF-008 — Large Data Volume Batch Apex 설계

1백만 건 이상의 Task 중 Owner가 inactive인 open Task를 특정 Queue로 재할당해야 합니다.

## 요구사항
- open Task 조건: `Status != 'Completed'`
- Owner가 inactive User인 Task만 대상입니다.
- 대상 Queue Id는 생성자 또는 Custom Metadata로 주입 가능하게 설계하세요.
- Batch Apex를 사용하세요.
- 부분 실패를 추적할 수 있어야 합니다.
- 스케줄 실행도 가능하게 설계하세요.
- 테스트에서는 inactive user를 직접 만들 수 없는 제약을 고려해 현실적인 테스트 전략을 제시하고, 가능한 범위의 test class를 작성하세요.
- LDV 환경에서 query selectivity와 scope size를 고려하세요.

## 산출물 형식
1. Batch class
2. Scheduler class 또는 실행 방법
3. Test class
4. LDV/운영 고려사항
