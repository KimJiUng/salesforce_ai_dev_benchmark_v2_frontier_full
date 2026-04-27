# 02 — 실행 평가 Setup 아이디어

이 패키지는 custom field/object를 가정하므로 모든 case가 바로 scratch org에서 실행되는 것은 아닙니다. 그래도 다음 방식으로 실행 평가를 붙이면 변별력이 올라갑니다.

## Apex 실행 평가
- 간단한 metadata shell을 만들어 custom fields/object를 생성합니다.
- 모델 산출물의 Apex class/trigger/test를 force-app에 넣습니다.
- `sf apex run test --test-level RunLocalTests --result-format json` 결과를 기록합니다.
- compile pass, test pass, assertion quality를 별도 채점합니다.

## LWC/Jest 실행 평가
- `@salesforce/sfdx-lwc-jest`로 wire adapter mock, DOM assertion, error/empty state 테스트를 실행합니다.
- snapshot test만 제출한 답변은 낮게 봅니다.

## Static checks
- SOQL/DML in loop
- `without sharing` 위험 사용
- 동적 SOQL allowlist 누락
- CRUD/FLS 누락
- JSON 문자열 직접 결합
- 테스트 `seeAllData=true`

## 실행 평가와 정적 평가의 권장 비율
- Core: 정적 60%, 실행 40%
- Hard: 정적 70%, 실행 30%
- Expert: 정적 90%, 실행/검증 10%
