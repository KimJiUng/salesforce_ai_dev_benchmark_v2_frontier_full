# EXPERT-SF-003 — Multi-team Salesforce Packaging / CI/CD Strategy

## 0. 요지

> 18,000개 metadata가 한 폴더에 모여 있고 10개 squad가 같은 핵심 객체를 동시에 수정 — **이 상태에서는 PR 검증이 4시간씩 걸리고 실패가 잦은 게 자연스럽다.**
> 한 번에 모든 것을 패키지화하려 하지 말고, **(a) 공통 토대(2nd Gen unlocked-foundation), (b) 도메인 분리, (c) 변동성 높은 영역은 unpackaged transitional 폴더**로 두는 **세 단계** 전략으로 진행.
> Phase 0(2주) → Phase 1(2개월) → Phase 2(6개월) → Phase 3(12개월) 진행. 기능 개발 중단 없음.

---

## 1. 가정 (Assumptions)

| # | 가정 | 리스크 |
|---|------|--------|
| A1 | 회사는 Unlocked Package(2GP)를 자유롭게 사용할 수 있는 라이선스 — namespace 없는 unlocked package 가능 | DX 활성/Dev Hub 라이선스 필요 |
| A2 | scratch org가 가능 (developer + LDV 가능 사이즈) | 일부 feature(예: CMS, Connect)는 scratch org에서 enable 필요 |
| A3 | "manual changes in production" 기록은 sandbox refresh로 사라지거나 git에 들어오지 않음 | recapture 작업이 첫 단추 — 주1회 git 동기 |
| A4 | release cadence weekly 유지 | 단계 전환은 weekly 안에 완료 가능한 단위로 |
| A5 | dev hub 1개, CI agent는 충분히 병렬 처리 가능 | scratch org 동시 한도(per dev hub 100/day)로 인한 throttle 가능 |

---

## 2. 현재 문제 분석 (RCA)

| # | 증상 | 원인 |
|---|------|------|
| P1 | 18k 파일, 1개 폴더 | 10개 squad가 같은 PR base에 충돌 — git merge cost 폭증 |
| P2 | PR 검증 4시간 | RunLocalTests 전체. metadata diff 없이 항상 full deploy |
| P3 | scratch org fail | org shape/features 미문서화 (definition file 부재 또는 부적절) |
| P4 | manual prod changes | git이 SOR이 아님 — release manager 신뢰 무너짐 |
| P5 | destructive change 부재 | rename/delete가 deploy되지 않음 → 누적 드리프트 |
| P6 | package version pinning 없음 | dependency 추적 불가, hot fix 시 어떤 버전이 prod에 있는지 불확실 |
| P7 | 250 permission set, 70 Flow, 130 Apex class, 90 LWC가 모두 한 폴더 | 권한 변경이 무관한 도메인을 unintended impact |
| P8 | weekly 잦은 실패 | validation deploy 의존 + test isolation 부재 (HARD-SF-005 패턴) |

---

## 3. Package 종류 선택 기준

| Package 유형 | 언제 사용 | 본 org 적용 |
|--------------|-----------|-------------|
| **Unlocked Package (no namespace)** — 'foundation' | 회사 내부에서 공유, 재사용, 버전 관리 | **Foundation** package + **도메인** package에 사용 (메인 패턴) |
| **Unlocked Package (with namespace)** — 'true 2GP' | 외부 배포/AppExchange | 본 org는 internal만이므로 일반적으로 namespace 없이 |
| **Org-Dependent Unlocked Package** | metadata가 org metadata에 강하게 의존 (e.g. record types, custom labels in target org) | **Transitional 영역**에 사용 — namespace 없는 unlocked만으로 deploy 안 되는 경우 |
| **Domain Package** (개념) | 한 squad이 단일하게 변경. (e.g. Sales-Lead, Service-Case) | 10개 squad → 5~7개 도메인 패키지로 묶음 |
| **Application Package** | 외부 사용자/customer-facing 단위 | Partner Community 같은 큰 단위 |

### 3.1 결정 매트릭스
> "이 metadata를 누가 변경하나? 누가 의존하나?" 두 차원으로 분류.

| Owners | Dependents | 권장 | 예 |
|--------|------------|------|-----|
| 1 squad | 다수 squad | **Foundation** | TriggerFramework, Logger, Account_Summary__c |
| 1 squad | 1 squad | **Domain** | Lead routing, Quote pricing |
| 다수 squad 변경 빈번 | 다수 | **Transitional unpackaged** | Account 표준 layout, profile (관리 governance 필요) |
| 외부 user | — | **App** | partner community |

> 변동성이 매우 높은 객체(Account, Opportunity 같은 공동 사용 객체의 layout/permset)는 **무리하게 패키징하지 않고** transitional unpackaged로 두되, **PR template + CODEOWNERS**로 governance.

---

## 4. Package boundary proposal (예시)

### 4.1 Dependency Graph
```
                    ┌────────────────────────┐
                    │  pkg-foundation        │
                    │  - TriggerFramework    │
                    │  - Logger              │
                    │  - TestDataFactory     │
                    │  - Custom Settings     │
                    │  - Common Permset      │
                    └─────┬──────────────────┘
                          │ depended-by
        ┌─────────────────┼─────────────────────────────────┐
        ▼                 ▼                                 ▼
┌──────────────┐  ┌──────────────────┐         ┌────────────────────┐
│ pkg-shared-  │  │ pkg-shared-data  │         │ pkg-integration    │
│ ui           │  │ - Account ext    │         │ - Integration_Msg  │
│ - c-data-grid│  │ - Opp ext        │         │ - Worker, Scheduler│
│   (HARD-004) │  │ - Quote ext      │         │ - ErpClient        │
└──────┬───────┘  └─────────┬────────┘         └─────────┬──────────┘
       │                    │                            │
       ▼                    ▼                            ▼
┌──────────────────────────────────────────────────────────────┐
│  Domain packages (각 squad 소유)                            │
│  pkg-sales-lead  pkg-sales-pipeline  pkg-service-case        │
│  pkg-cpq-quote   pkg-billing-int     pkg-partner-experience  │
└──────────────────────────────────────────────────────────────┘
       │ all may depend on foundation/shared
       ▼
┌──────────────────────────────────────────────────────────────┐
│  Application packages (외부/큰 단위)                        │
│  pkg-app-partner-portal                                     │
└──────────────────────────────────────────────────────────────┘

[ unpackaged transitional ]
  - Profiles (250 permsets는 패키지화, 단 표준 profile은 unpackaged)
  - Page Layouts 일부
  - Record Types (다수 squad 공유)
  - Org-wide Custom Settings (ENV별 instance values)
```

### 4.2 도메인 → squad 매핑 (예)
| Domain Package | Squad |
|----------------|-------|
| pkg-sales-lead | LeadOps |
| pkg-sales-pipeline | Pipeline |
| pkg-cpq-quote | Quote |
| pkg-service-case | Service |
| pkg-service-entitlement | Service-Ent |
| pkg-billing-integration | Integration |
| pkg-partner-experience | Partner |
| pkg-marketing | Marketing (있다면) |

> 10 squad는 위 7~8 domain package로 묶고, 일부 squad는 같은 package를 공유 (CODEOWNERS로 폴더 권한 분리).

---

## 5. `sfdx-project.json` 예시

### 5.1 Bad → Good

**Before** (fixture):
```json
{
  "packageDirectories": [{ "path": "force-app", "default": true }],
  "namespace": "",
  "sourceApiVersion": "61.0"
}
```

**After** (단계 1 — 일부 패키지만 분리한 transitional state):
```json
{
  "packageDirectories": [
    {
      "path": "packages/foundation",
      "package": "pkg-foundation",
      "versionName": "Foundation 1.0",
      "versionNumber": "1.0.0.NEXT",
      "default": false
    },
    {
      "path": "packages/shared-ui",
      "package": "pkg-shared-ui",
      "versionName": "Shared UI 1.0",
      "versionNumber": "1.0.0.NEXT",
      "default": false,
      "dependencies": [
        { "package": "pkg-foundation", "versionNumber": "1.0.0.LATEST" }
      ]
    },
    {
      "path": "packages/shared-data",
      "package": "pkg-shared-data",
      "versionName": "Shared Data 1.0",
      "versionNumber": "1.0.0.NEXT",
      "default": false,
      "dependencies": [
        { "package": "pkg-foundation", "versionNumber": "1.0.0.LATEST" }
      ]
    },
    {
      "path": "packages/integration",
      "package": "pkg-integration",
      "versionName": "Integration 1.0",
      "versionNumber": "1.0.0.NEXT",
      "default": false,
      "dependencies": [
        { "package": "pkg-foundation", "versionNumber": "1.0.0.LATEST" },
        { "package": "pkg-shared-data", "versionNumber": "1.0.0.LATEST" }
      ]
    },
    {
      "path": "packages/sales-lead",
      "package": "pkg-sales-lead",
      "versionName": "Sales Lead 1.0",
      "versionNumber": "1.0.0.NEXT",
      "default": false,
      "dependencies": [
        { "package": "pkg-foundation", "versionNumber": "1.0.0.LATEST" },
        { "package": "pkg-shared-ui", "versionNumber": "1.0.0.LATEST" },
        { "package": "pkg-shared-data", "versionNumber": "1.0.0.LATEST" }
      ]
    },
    {
      "path": "packages/cpq-quote",
      "package": "pkg-cpq-quote",
      "versionName": "CPQ Quote 1.0",
      "versionNumber": "1.0.0.NEXT",
      "default": false,
      "dependencies": [
        { "package": "pkg-foundation", "versionNumber": "1.0.0.LATEST" },
        { "package": "pkg-shared-ui", "versionNumber": "1.0.0.LATEST" },
        { "package": "pkg-shared-data", "versionNumber": "1.0.0.LATEST" }
      ]
    },
    {
      "path": "force-app",
      "default": true
    }
  ],
  "namespace": "",
  "sourceApiVersion": "61.0",
  "packageAliases": {
    "pkg-foundation": "0Ho...AAB",
    "pkg-shared-ui": "0Ho...AAC",
    "pkg-shared-data": "0Ho...AAD",
    "pkg-integration": "0Ho...AAE",
    "pkg-sales-lead": "0Ho...AAF",
    "pkg-cpq-quote": "0Ho...AAG"
  },
  "plugins": {
    "sfdx-cli": { "concurrentDeploy": true }
  }
}
```
- `force-app`은 **transitional unpackaged** 영역으로 유지 (default=true) — 아직 패키지로 분리 못한 metadata가 이곳에 남는다.
- `dependencies`로 graph 명시.
- `versionNumber: 1.0.0.NEXT`은 build 시 자동 증가.

### 5.2 scratch org definition (`config/project-scratch-def.json`)
```json
{
  "orgName": "Multi-team CI",
  "edition": "Enterprise",
  "features": ["EnableSetPasswordInApi","Communities","ContactsToMultipleAccounts"],
  "settings": {
    "lightningExperienceSettings": { "enableS1DesktopEnabled": true },
    "mobileSettings": { "enableS1EncryptedStoragePref2": false },
    "communitiesSettings": { "enableNetworksEnabled": true }
  }
}
```
- "scratch orgs fail because shape undocumented" 직격: features/settings를 명시. 매 PR에서 scratch org 생성 → deploy → test.

---

## 6. CI/CD Pipeline Design

### 6.1 PR validation (목표 < 30분)
```
[Push to feature branch]
  ├─ sfdx-git-delta로 변경 metadata 산출
  ├─ 변경된 package 산출 (어떤 path 아래에 있나)
  ├─ Static analysis (apex-pmd, sfdx-scanner, eslint, jest) — affected만
  ├─ Build affected packages (sf package version create --skip-validation for fast iteration)
  ├─ Spin up scratch org with shape (config/project-scratch-def.json)
  ├─ Install dependent package versions (latest beta or pinned)
  ├─ Deploy CHANGED package source to scratch org (sf project deploy start)
  ├─ Run TESTS:
  │     - 변경된 package의 모든 Apex test
  │     - dependent package의 affected test (간단 mapping)
  │     - LWC Jest (변경된 LWC + 의존)
  ├─ Coverage gate: changed/new ≥ 80%
  └─ Destructive change preview (sfdx-git-delta --output-dir destructive)
```

### 6.2 Validation deploy (Full Copy Sandbox)
- main merge 전: validation deploy on Full Copy.
- **RunSpecifiedTests** + impacted tests + nightly RunLocalTests.
- 4시간 → 30분 ~ 1시간 목표.

### 6.3 Production
- quick deploy (validation 결과 24h 재사용).
- Hot fix path: `release/x.y.z-hotfix` 브랜치에서 같은 pipeline 빠르게 (scratch + validation + quick deploy).

### 6.4 Scratch org strategy
- PR마다 scratch org 1개 (CI 종료 후 삭제) — DevHub 한도 내.
- 무거운 PR은 scratch org 재사용 cache (`sf org create scratch --duration-days 7`).
- LDV/integration test는 별도 sandbox (UAT) 사용.

### 6.5 Sandbox strategy
| Sandbox | 용도 | 새로고침 |
|---------|------|---------|
| dev (squad당 1) | 임시 작업, 데이터 일부 | weekly auto |
| Integration | squad간 결합 테스트, ERP mock | nightly |
| Full Copy UAT | UAT, validation deploy target | monthly |
| Pre-prod | mirror prod, smoke + perf | quarterly |
| Production | 실서비스 | — |

### 6.6 Destructive changes
- PR마다 `sfdx-git-delta`가 `destructiveChanges.xml` 자동 생성.
- 별도 `pre/destructive` `post/destructive` 디렉토리로 commit.
- production deploy 시 `--manifest=manifest/package.xml --predestructivechanges=manifest/destructive/destructiveChanges.xml` 같은 패턴.
- Profile/PermissionSet 영향 큰 destructive는 **2단계 deploy** (referenced metadata 먼저 제거, 다음 release에서 destructive).

### 6.7 Rollback
- package version pinning이 곧 rollback 단위.
- 이전 package version으로 install → drift된 metadata는 sf project retrieve로 capture 후 별 PR.
- profile/permset 변경은 rollback 어려움 → snapshot 보존 + change log.

### 6.8 Feature flags
- `Feature_Toggle__mdt` Custom Metadata 전용 패키지(`pkg-feature-toggles`).
- 각 새 기능은 toggle 뒤에 두고 prod 배포 → enable은 별도 metadata deploy.
- Apex 코드는 `FeatureToggle.isEnabled('FOO')` 호출.

---

## 7. 권한·Profile·PermSet·Flow·LWC·Trigger framework가 package 경계에 미치는 영향

### 7.1 Profile / Permission Set
- **Profile은 패키지화 어렵다** — 표준 profile은 가능하나 custom은 모든 권한이 합쳐지므로 충돌 큼. 본 org의 250 permset은 **package별로 나누되 profile은 transitional unpackaged 또는 별도 'permission' package**.
- **Muting Permission Set**으로 패키지 권한을 squad별로 끄고 켤 수 있게 함.
- 모든 신규 권한은 **Permission Set**으로 (profile 직접 수정 금지).

### 7.2 Flow
- 70 Flow → record-triggered Flow와 autolaunched Flow를 명확히 분리.
- record-triggered Flow는 **객체별 1개로 통합** (기존 fragmented Flow를 하나의 owner squad에 위임).
- 같은 객체에 squad 2개가 trigger Flow를 동시에 만들면 race가 생기므로 **객체별 owner squad** 명시.

### 7.3 LWC
- 90 LWC → 공통 component(`c-data-grid`, `c-toast-helper`, ...)는 `pkg-shared-ui`.
- 도메인 LWC는 도메인 package.
- LWC 간 dependency는 패키지 dependency로 표현.

### 7.4 Apex Trigger Framework
- **단일 framework**(예: 사내 표준 `pkg-foundation`이 제공)에 모두 의존.
- 객체당 trigger 1개, handler는 squad별 — handler 클래스만 도메인 package에 위치.
- bypass switch는 foundation에서.

### 7.5 Custom Object 공유
- Account, Opportunity, Quote__c는 다수 squad이 field를 추가 → 객체 자체는 `pkg-shared-data`에서 정의, **field 단위로 fine-grained ownership** (CODEOWNERS).
- 객체별 layout은 transitional unpackaged.
- 새 field는 squad가 자기 package(또는 shared-data PR)에 추가하되, validation rule/required 정의는 shared-data 소유 squad의 review 필수.

---

## 8. Transitional Architecture (완전 이행 전)

```
[ Year 0 - Now ]               [ Year 1 - Phase 1 ]            [ Year 2 - Phase 3 ]
force-app monolith        →    pkg-foundation 분리              모든 도메인 패키지 분리
                               + 도메인 1개 분리                 force-app 잔여 < 1k files
                               + transitional 폴더               transitional shrinking
```

### 8.1 단계
1. **Phase 0 (1~2주)**: dev hub, scratch shape, sfdx-git-delta, CI scaffolding. force-app 그대로. CI를 'changed-only' 모드로 우선 단축 (validation deploy 4h → 1.5h).
2. **Phase 1 (1~2개월)**:
   - `pkg-foundation` 분리(TriggerFramework, Logger, TestDataFactory).
   - `pkg-shared-ui` 분리(common LWC).
   - `pkg-integration` 분리(Integration_Message + Worker, HARD-SF-002 코드).
   - 1개 도메인 분리 (가장 isolated한 squad — 보통 partner-experience or marketing).
3. **Phase 2 (3~6개월)**:
   - 4~5개 도메인 추가 분리.
   - destructive changes 프로세스 도입.
   - Profile은 unpackaged 유지하면서 Muting PermissionSet 도입.
4. **Phase 3 (6~12개월)**:
   - 모든 squad이 자기 package 보유.
   - force-app은 layout/profile 일부 + 외부 manage 안 되는 metadata만 잔여.
   - prod manual change는 git lock으로 차단(release manager 절차).

### 8.2 동시 운영 원칙
- transitional 기간 동안 **같은 metadata가 두 곳에 있지 않게**: 한 metadata가 패키지로 옮겨가면 force-app에서 즉시 삭제(destructive change).
- PR template에 'destination package' 필드 — 신규 metadata는 package에 직접 추가.

---

## 9. Governance / Rollout

### 9.1 Governance
| 항목 | 룰 |
|------|----|
| CODEOWNERS | 패키지/폴더별 squad 매핑. 외부 squad는 review 1+ 필요 |
| PR template | 'package impact', 'destructive', 'feature flag' 체크 |
| Architecture Council | 주1회. 신규 package boundary 결정 |
| Drift detection | nightly job: prod retrieve vs git diff. drift 발견 시 ticket 자동 |
| Manual prod change | 금지. emergency만 허용, 즉시 git PR화 |

### 9.2 Rollout 주차별
| 주차 | 산출물 |
|------|--------|
| W1 | sfdx-project.json transitional 구조, sfdx-git-delta CI integration |
| W2 | pkg-foundation 분리 + PR validation 단축 |
| W3-W4 | pkg-shared-ui, pkg-shared-data, pkg-integration 분리 |
| W5-W8 | 첫 도메인 패키지 분리 (partner or marketing) |
| W9-W12 | destructive process 도입, profile→permset 마이그레이션 시작 |
| Q2 | 도메인 4~5개 분리 |
| Q3 | 모든 squad 자기 package 보유 |
| Q4 | drift 0 + change log 정착 |

### 9.3 Risk register
| Risk | 완화 |
|------|------|
| Profile 충돌 | profile은 unpackaged 유지 + Muting PermSet |
| Package version sprawl | 매 release마다 version pin lock file |
| dependency hell | dependency graph 시각화, council review |
| dev velocity drop in transition | platform engineering track 분리 |
| LDV scratch org 한계 | UAT/perf는 별 sandbox 사용 |

---

## 10. Metrics

| 지표 | 목표 |
|------|------|
| PR validation time p95 | < 30분 (현 4h) |
| CI green rate | > 90% |
| Validation deploy time (full copy) | < 1h |
| Production drift (prod ↔ git) | < 50 files |
| Manual prod change incidents | < 1 / month |
| Package count | 10~12 (적정점) |
| Test count change in transition | non-decreasing |
| Coverage on changed classes | ≥ 80% |
| Hot-fix lead time | < 2h |

---

## 11. 산출 매핑

1. **현재 문제 분석** → §2
2. **package boundary proposal** → §3, §4
3. **sfdx-project.json 예시** → §5
4. **CI/CD pipeline design** → §6
5. **rollout roadmap & governance** → §8, §9
- **권한/Flow/LWC/Trigger framework 영향** → §7
- **transitional architecture** → §8

---

## 12. 알려진 한계

- **DevHub scratch org 한도**: 100/day로 squad가 많으면 빠르게 소진. 일부 PR은 sandbox 재사용 필요.
- **profile 패키지화**: 진정한 분리는 어렵고, Muting PermSet도 운영 복잡도 증가.
- **drift cleanup**: prod에서 git으로 가져올 때 필드 변경/삭제는 manual review 필요. 자동화는 60% 정도 가능.
- **package dependency graph 변경**: 한번 정해진 dependency를 뒤집으려면 deprecate cycle 필요 — graph 결정은 신중.
