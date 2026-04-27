Field service mobile requirements:
- Technicians must view Account, Asset, WorkOrder, Entitlement, and recent Cases while offline.
- They can create inspection notes offline and sync later.
- Conflict resolution: if entitlement changed while offline, user must see a sync warning and cannot close WorkOrder until refreshed.
- The desktop version should use richer filtering and dynamic GraphQL variables.
- Mobile offline rollout starts with 200 pilot users, then 4,000 users.

Known issues:
- Current LWC uses lightning/graphql v2 everywhere and fails mobile offline tests.
- The component assumes online refreshApex works after every mutation.
- Jest tests cover happy path only.
