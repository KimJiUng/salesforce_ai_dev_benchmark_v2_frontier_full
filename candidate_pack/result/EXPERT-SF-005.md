# EXPERT-SF-005 - Mobile Offline LWC and GraphQL/LDS Data Architecture

## 1. Data access decision record

Decision:

- Desktop online uses `lightning/graphql` for richer filtering and dynamic query shapes.
- Mobile offline uses LDS/UI API-supported offline data access and `lightning/uiGraphQLApi` only where offline support is verified for the target Salesforce mobile runtime.
- Mutations for offline inspection notes use LDS/createRecord-compatible objects so changes can sync later.

Rationale:

- Current LWC uses `lightning/graphql` v2 everywhere and fails mobile offline tests.
- Field technicians must see Account, Asset, WorkOrder, Entitlement, and recent Cases while offline.
- Offline close of WorkOrder must be blocked if entitlement data is stale or changed during sync.

## 2. LWC/data service architecture

Shared component structure:

- `fieldServiceWorkspace`: parent container and mode detector.
- `fieldServiceDataService`: JS module exposing `loadContext`, `createInspectionNote`, `refresh`, `getStaleWarnings`.
- `desktopDataProvider`: uses `lightning/graphql` with dynamic variables and richer filters.
- `mobileOfflineDataProvider`: uses LDS/UI API/offline-supported adapters and prefetch-scoped records.
- `entitlementGuard`: validates entitlement freshness before close.
- `syncStatusBanner`: shows stale/offline/conflict warnings.

Data scope for offline prefetch:

- Assigned WorkOrders for the technician for the next N days.
- Related Account fields: Name, Service Tier, BillingCountry.
- Related Assets for assigned WorkOrders.
- Related Entitlement fields: Status, EndDate, Remaining Hours.
- Recent Cases for the same Account/Asset with region-specific visible fields.

Security:

- Rely on UI API/LDS for CRUD/FLS/sharing in the client data path.
- Region field visibility is represented by permission sets and field-level security.
- Partner subcontractors use separate permission sets and a reduced Case field set.
- Server-side Apex, if needed, must use `inherited sharing`, user-mode SOQL, and DTOs.

## 3. GraphQL/query examples and fallback pseudo-code

Desktop online GraphQL:

```js
import { gql, graphql } from 'lightning/graphql';

export const DESKTOP_QUERY = gql`
    query workOrderContext($workOrderId: ID!, $caseLimit: Int!) {
        uiapi {
            query {
                WorkOrder(where: { Id: { eq: $workOrderId } }, first: 1) {
                    edges {
                        node {
                            Id
                            Status { value }
                            Priority { value }
                            Account {
                                Id
                                Name { value }
                                Service_Tier__c { value }
                                BillingCountry { value }
                            }
                            Asset {
                                Id
                                SerialNumber { value }
                                Status { value }
                                InstallDate { value }
                            }
                            Entitlement {
                                Id
                                Status { value }
                                EndDate { value }
                                Remaining_Hours__c { value }
                            }
                        }
                    }
                }
                Case(first: $caseLimit, orderBy: { LastModifiedDate: { order: DESC } }) {
                    edges {
                        node {
                            Id
                            CaseNumber { value }
                            Status { value }
                            Subject { value }
                            LastModifiedDate { value }
                        }
                    }
                }
            }
        }
    }
`;
```

Provider selection:

```js
export function createDataProvider({ isMobileOffline }) {
    return isMobileOffline ? new MobileOfflineDataProvider() : new DesktopGraphqlDataProvider();
}
```

Mobile provider:

```js
class MobileOfflineDataProvider {
    async loadContext(workOrderId) {
        // Use LDS/UI API/offline-supported records already in mobile briefcase scope.
        // Compose Account, Asset, WorkOrder, Entitlement, and Cases from local cache.
    }

    async createInspectionNote(fields) {
        // Use createRecord so the note can be queued and synced by Salesforce mobile offline.
    }
}
```

## 4. Offline sync and conflict strategy

- Show a persistent offline/stale-data banner when the device is offline or data age exceeds policy.
- Inspection notes can be created offline and synced later.
- WorkOrder close requires entitlement freshness:
  - If entitlement changed while offline, sync reports conflict.
  - User sees warning and cannot close WorkOrder until refreshed online.
- Store `LastKnownEntitlementHash` or compare `LastModifiedDate`/relevant fields during sync validation.
- Conflicts are resolved by refreshing Entitlement and requiring user confirmation or supervisor review.
- Do not assume `refreshApex` works offline; queue refresh intent and retry when online.

## 5. Test strategy and rollout plan

Jest:

- Desktop provider builds GraphQL variables and parses Account/Asset/Entitlement/Case data.
- Mobile provider renders from LDS-style cached data.
- Stale entitlement warning blocks close action.
- Offline inspection note creation queues successfully.
- Error path for sync conflict is shown, not swallowed.

Mobile offline acceptance:

- Pilot user opens assigned WorkOrder online, goes offline, restarts app, and still sees scoped records.
- User creates inspection note offline and sees pending sync status.
- Entitlement changes on server while user is offline; sync warns and blocks WorkOrder close.
- Partner subcontractor sees reduced Case fields.

Rollout:

- Pilot with 200 technicians in one region.
- Monitor sync conflicts, stale data warnings, note sync failures, and close-block rate.
- Expand to 4,000 users after offline briefcase scope and performance are stable.

## 6. Code reuse between desktop and mobile

- Reuse presentation components and DTO shape.
- Split data providers behind a shared interface.
- Keep desktop-only filters in the desktop provider.
- Keep offline constraints explicit in the mobile provider instead of hiding them behind the same GraphQL call.
- Share security assumptions through permission sets and UI API field sets, not hard-coded client filtering.
