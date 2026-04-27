# BENCH-SF-012 — GraphQL wire on Account record page

## Files
- `accountWithContactsGraphql/accountWithContactsGraphql.js`
- `accountWithContactsGraphql/accountWithContactsGraphql.html`
- `accountWithContactsGraphql/accountWithContactsGraphql.js-meta.xml`

## 1. GraphQL query + variables
```graphql
query AccountWithContacts($recordId: ID!, $first: Int!, $after: String) {
  uiapi {
    query {
      Account(where: { Id: { eq: $recordId } }, first: 1) {
        edges {
          node {
            Id
            Name { value }
            Industry { value }
            Contacts(first: $first, after: $after,
                     orderBy: { LastName: { order: ASC } }) {
              edges { node { Id  Name { value }  Email { value } } }
              pageInfo { hasNextPage  endCursor }
              totalCount
            }
          }
        }
      }
    }
  }
}
```
Variables: `{ recordId, first: 25, after: null | <endCursor> }`.

## 2. Error / loading / refresh handling
- `loading` toggled around the wire.
- `error` set from `errors[0].message` (GraphQL never throws — errors come back in the result).
- Refresh: `refreshGraphQL(this._wired)` — the only correct way to invalidate the LDS cache for this wire. We also reset `afterCursor` so we paginate from the top.

## 3. Pagination
- `pageInfo.hasNextPage` + `endCursor` consumed by the "Load more" button which sets `afterCursor`. The `variables` getter is reactive, so the wire re-fires.
- Always pass `first` to bound result size (default to 25).

## 4. Object/field security
- `lightning/uiGraphQLApi` honors **CRUD/FLS** of the running user automatically — fields the user can't see are returned as `null` (not "missing field" errors).
- Sharing rules apply: a user without record access to the Account simply sees an empty `Account.edges`. Handle that as "Account not found".
- For region-specific FLS, the same query works for all regions; the response shape is consistent and missing fields render as empty UI.

## 5. Mobile Offline — required → DON'T use `lightning/graphql`
- Salesforce Mobile **Offline** does NOT cache GraphQL responses; LDS-aware adapters (`getRecord`, `getRelatedListRecords`, `lightning/uiRecordApi`) are the supported path for offline.
- For mobile-offline-required components, use `getRecord` + `getRelatedListRecords` (or `getRecordNotifyChange`); see EXPERT-SF-005.

## 6. Decision matrix — when to pick what
| Use case | Best adapter | Why |
|----------|--------------|-----|
| Single record + simple related list, online only | `getRecord` + `getRelatedListRecords` | Native LDS cache, simplest. |
| Complex parent + filtered/paginated children | `lightning/graphql` | One round-trip, dynamic variables. |
| Mobile Offline mandatory | `getRecord` + LDS-aware adapters | GraphQL is not cached offline. |
| Cross-object aggregation, computations | Apex `cacheable=true` | Complex SOQL / aggregate queries. |
| Heavy filtering, dynamic SOQL, audit logging | Apex (no cache) | When LDS fields cannot express it. |

## 7. Jest test strategy
- Mock `lightning/uiGraphQLApi`:
  ```js
  jest.mock('lightning/uiGraphQLApi', () => ({
      gql: (strings) => strings.join(''),
      graphql: jest.fn(),
      refreshGraphQL: jest.fn().mockResolvedValue(undefined)
  }), { virtual: true });
  ```
- Use the wire adapter helper to `.emit({ data: ... })` and `.error({ ... })`.
- Three scenarios: success+pagination (assert "Load more" appears when `hasNextPage`), empty edges (no contacts message), error path (GraphQL `errors`).
- Refresh: call `handleRefresh()`, await microtask, assert `refreshGraphQL` called with the wired result.

## 8. Notes & assumptions
- `lightning/uiGraphQLApi` requires API 58.0+ — `meta.xml` declares 61.0.
- We project Contact fields minimally (`Id`, `Name`, `Email`) to keep payload small for mobile networks.
- For very large child lists, consider a server-side limit on the relationship and surface a "view all in list view" link instead of unbounded scroll.
