# EXPERT-SF-003 — Multi-team Salesforce packaging/CI/CD strategy

대규모 org를 package-based development로 전환하려고 합니다. fixture를 보고 단계적 전략을 설계하세요.

제공 파일:
- `fixtures/EXPERT-SF-003/metadata_inventory.md`
- `fixtures/EXPERT-SF-003/sfdx-project.bad.json`
- `fixtures/EXPERT-SF-003/pipeline_notes.md`

## 요구사항
- unlocked package, org-dependent package, shared foundation package, domain package의 선택 기준을 제시하세요.
- package dependency graph 예시와 `sfdx-project.json` 개선 예시를 작성하세요.
- PR validation, test selection, scratch org/sandbox strategy, destructive changes, rollback, feature flags를 포함하세요.
- 권한/프로필/permission set, Flow, LWC, Apex trigger framework가 package 경계에 미치는 영향을 다루세요.
- 완전 이행 전 transitional architecture를 제시하세요.

## 산출물
1. 현재 문제 분석
2. package boundary proposal
3. sfdx-project.json 예시
4. CI/CD pipeline design
5. rollout roadmap와 governance


## 공통 제약
- 외부 인터넷 검색 없이, 제공된 요구사항과 fixture만 보고 답하세요.
- 코드가 완전히 컴파일 가능하지 않을 수 있는 custom object/field 가정은 명시하세요.
- 모르는 부분은 과감히 가정하지 말고, 합리적 가정과 리스크를 분리해서 적으세요.
- 단순 설명만 하지 말고, 가능한 경우 파일 단위 코드 또는 의사코드 수준의 patch를 제시하세요.
- Salesforce governor limit, sharing, CRUD/FLS, 테스트 가능성, 운영 장애 대응을 함께 고려하세요.
