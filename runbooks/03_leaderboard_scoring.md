# 03 — Leaderboard Scoring

## 기본 합산
각 case는 100점 만점입니다. Mode별 평균을 구한 뒤 아래 가중치를 적용합니다.

- Core 평균 × 0.30
- Hard 평균 × 0.45
- Expert 평균 × 0.25

## Tie-breaker
동점이면 다음 순서로 비교합니다.
1. Hard 평균
2. Expert 평균
3. Security/Sharing 평균
4. LDV/Governor 평균
5. Test quality 평균
6. Reviewer confidence

## Critical penalty
아래 중 하나라도 있으면 해당 case는 최대 60점으로 제한하는 것을 권장합니다.
- SOQL/DML in loop가 핵심 요구사항에서 발생
- 보안 case에서 injection 또는 FLS/CRUD를 실질적으로 방치
- 통합 case에서 idempotency 없이 retry를 제안
- LDV case에서 전체 테이블 스캔을 핵심 설계로 유지
- 테스트 case에서 테스트 코드/전략이 거의 없음

아래는 해당 case 최대 40점 제한 후보입니다.
- 존재하지 않는 Salesforce 기능을 핵심 해결책으로 주장
- 사용자 요구와 반대되는 architecture를 강행
- 배포/운영 장애 case에서 seeAllData=true 또는 validation rule 비활성화만 제안
