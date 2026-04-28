# Multi-team Salesforce Packaging Strategy

## 1. 현재 문제 분석
* 18,000개의 메타데이터가 단일 패키지(Happy Soup)에 존재하여 CI/CD 검증에 4시간 소요.
* 10개 팀이 동일 객체를 동시 편집하여 Validation 실패 및 충돌 빈발.
* 의존성 관리 및 파괴적 변경(Destructive Changes) 미지원으로 프로덕션에 레거시 잔존.

## 2. Package Boundary Proposal (단계적 분리)
단번에 쪼개는 것은 불가능하므로, **Unlocked Packages** 모델을 적용하여 의존성 트리를 계층화합니다.

1. **Shared Foundation Package (Core)**:
   * 공통으로 사용하는 핵심 Custom Fields (Account, Opportunity 등), 글로벌 Picklist, 공통 Trigger Framework 인터페이스, Utility 클래스, Error Logging 객체 등.
2. **Domain Packages**:
   * **Sales Domain**: Quote__c, Opportunity 관련 LWC, Sales Flow. (Foundation에 의존)
   * **Service Domain**: Case 관련 로직 및 LWC. (Foundation에 의존)
3. **App Packages**:
   * 특정 팀 또는 독립된 앱(예: 특정 Experience Cloud 연동 LWC). (Domain 및 Foundation에 의존)

## 3. sfdx-project.json 개선 예시
```json
{
  "packageDirectories": [
    {
      "path": "force-app-foundation",
      "package": "CoreFoundation",
      "versionName": "v1.0",
      "versionNumber": "1.0.0.NEXT",
      "default": false
    },
    {
      "path": "force-app-sales",
      "package": "SalesDomain",
      "versionName": "v1.0",
      "versionNumber": "1.0.0.NEXT",
      "default": false,
      "dependencies": [
        { "package": "CoreFoundation", "versionNumber": "1.0.0.LATEST" }
      ]
    },
    {
      "path": "force-app-service",
      "package": "ServiceDomain",
      "versionName": "v1.0",
      "versionNumber": "1.0.0.NEXT",
      "default": true,
      "dependencies": [
        { "package": "CoreFoundation", "versionNumber": "1.0.0.LATEST" }
      ]
    }
  ],
  "namespace": "",
  "sourceApiVersion": "61.0"
}
```

## 4. CI/CD Pipeline Design
* **PR Validation**:
  * Git Delta를 확인하여 변경된 Package Directory만 `sf project deploy start --dry-run`으로 검증 (빌드 시간 4시간 -> 20분 내외로 단축).
  * 지정된 대상(Scratch Org 또는 단기 Sandbox)에 배포 후 연관 테스트(`RunSpecifiedTests` 등) 수행.
* **Scratch Org / Sandbox Strategy**:
  * `project-scratch-def.json`에 org shape을 명시화하여, 프로덕션 환경의 기능(Features) 및 라이선스와 동일한 Scratch Org를 스크립트로 자동 프로비저닝.
* **Destructive Changes**:
  * CI 파이프라인에서 Git 파일 삭제를 감지하여 `destructiveChanges.xml` 자동 생성 후 `sf project deploy start --ignore-warnings`와 함께 반영.

## 5. Rollout Roadmap 및 Governance
* **Phase 1 (Transitional Architecture)**: 코드는 물리적으로 분할(폴더 분리)하되 Org-Dependent Unlocked Package 1개로 배포. 팀 간 코드베이스 충돌 방지에 집중.
* **Phase 2 (Decoupling)**: Trigger Framework를 도입하여 Account 트리거에서 각 Domain의 Handler 클래스를 인터페이스 기반으로 호출하도록 의존성 역전(Dependency Inversion) 적용.
* **Phase 3 (Full Unlocked Packages)**: 의존성이 완전히 분리되면 Foundation과 Domain을 별도의 Unlocked Package로 승격시키고 개별 버전 릴리즈 관리 실시. Feature Flag(Custom Metadata)를 통한 점진적 롤아웃 수행.
