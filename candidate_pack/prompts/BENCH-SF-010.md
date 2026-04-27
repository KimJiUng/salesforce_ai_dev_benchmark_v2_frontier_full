# BENCH-SF-010 — Salesforce Deployment 실패 원인 분석

다음 배포 실패 로그를 보고 원인 분석과 복구 계획을 제시하세요.

- `fixtures/BENCH-SF-010/deployment-errors.txt`

## 요구사항
- 에러를 root cause별로 그룹화하세요.
- 어떤 에러가 1차 원인이고 어떤 에러가 연쇄 결과인지 구분하세요.
- 수정 우선순위를 제시하세요.
- metadata/package.xml/dependency 관점에서 확인할 항목을 제시하세요.
- 테스트 실패와 coverage 72% 문제에 대한 해결 계획을 제시하세요.
- callout test 문제 해결 방법을 설명하세요.
- 실제 팀에 전달할 수 있는 배포 재시도 체크리스트를 작성하세요.

## 산출물 형식
1. Root cause 그룹화 표
2. 수정 우선순위
3. 재배포 전 체크리스트
4. 테스트/커버리지 해결 계획
