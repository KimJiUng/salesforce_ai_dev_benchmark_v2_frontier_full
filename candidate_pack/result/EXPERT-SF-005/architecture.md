# EXPERT-SF-005 Mobile Offline Data Architecture

## 1. Data Access Decision Record
* **GraphQL vs UI API**: 현재 LWC가 `lightning/graphql` v2를 기반으로 구축되어 있으므로, Desktop Online과의 코드 재사용성을 극대화하기 위해 **GraphQL Wire Adapter를 기반으로 Mobile Offline을 구성**합니다. 최근 업데이트로 Salesforce Mobile Offline Briefcase와 연동하여 GraphQL의 오프라인 프리페치(Prefetch) 캐시를 지원합니다.
* **Fallback (UI API)**: 만약 계층형 데이터 프리페치 규칙이 너무 복잡하여 Briefcase와 GraphQL 간 연동에 한계가 있다면, **LDS UI API (`getRecord`, `getRelatedListRecords`)**를 하이브리드로 사용하여 오프라인 안정성을 보강할 수 있습니다. 본 설계는 GraphQL 중심으로 서술합니다.

## 2. Offline Sync & Conflict Strategy
* **Stale Data Warning & Conflict Resolution**: 오프라인 상태에서 사용자가 WorkOrder를 편집/완료하려고 할 때, 오프라인 전환 시점의 Entitlement를 기준으로 통과했더라도 서버 동기화 시점(Online 복귀 시)에 충돌이 날 수 있습니다.
* **해결책**:
  1. **Sync Drafts**: 오프라인 중의 변경사항은 로컬 큐(Drafts)에 보관.
  2. **getRecordNotifyChange / refreshGraphQL**: Online 상태로 복귀 감지 시 즉각 최신 데이터를 가져옴.
  3. **충돌 처리 (Conflict)**: LWC에 `lightning-messages` 또는 custom warning banner를 두어 "Entitlement changed on server. Please review before closing." 메시지를 표시. 오프라인 수정분은 서버 저장 시 `If-Unmodified-Since` 혹은 버저닝 메커니즘을 두어 안전하게 병합하거나 차단합니다.

## 3. FLS/CRUD 및 Region Visibility
* 오프라인 Briefcase Rules 설정 시 사용자 Profile/Permission Set의 권한이 그대로 적용되어 기기로 다운로드됩니다.
* 하도급 파트너(Subcontractor)나 지역(Region) 기반 필드 보안 제약은 Briefcase의 필터 및 GraphQL 쿼리 실행 시의 서버 사이드 보안 모델이 적용되어, 권한 없는 필드는 애초에 기기 캐시로 내려오지 않습니다. UI 코드에서 `?.value` 체이닝을 활용해 UI가 깨지지 않게 방어합니다.

## 4. GraphQL Query Pattern (Draft)
```javascript
import { gql, graphql } from 'lightning/graphql';

// $statusFilter can be passed dynamically for Desktop, but bound statically for Mobile Offline Prefetch rules
const WORK_ORDER_QUERY = gql`
    query offlineWorkOrder($woId: ID!) {
        uiapi {
            query {
                WorkOrder(where: { Id: { eq: $woId } }) {
                    edges {
                        node {
                            Id
                            Status { value }
                            Asset {
                                SerialNumber { value }
                            }
                            Account {
                                Name { value }
                                Service_Tier__c { value }
                            }
                            Entitlement {
                                Status { value }
                            }
                        }
                    }
                }
            }
        }
    }
`;
```

## 5. 테스트 전략 (Mobile Offline Acceptance)
1. **Jest Test**: GraphQL mock 데이터를 이용해 온라인 모드에서의 데이터 렌더링 검증.
2. **오프라인 시뮬레이션 Test**: `@salesforce/sfdx-lwc-jest` 환경에서 네트워크 단절 상태(예외/에러 객체) 모의하여 오프라인 경고 메시지가 노출되는지 검증.
3. **UTAM (UI Test Automation Model)**: Mobile Offline 테스트 앱을 통해 실제 기기나 에뮬레이터에서 'Airplane Mode'를 켜고 생성한 Inspection Note가 Draft 큐에 쌓이는지 E2E 테스트 자동화.
