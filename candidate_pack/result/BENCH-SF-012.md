# BENCH-SF-012 - LWC GraphQL Wire Adapter

## 1. LWC JS/HTML snippet

`accountContactsGraphql.js`

```js
import { LightningElement, api, wire } from 'lwc';
import { gql, graphql, refreshGraphQL } from 'lightning/graphql';

const ACCOUNT_CONTACTS_QUERY = gql`
    query accountContacts($accountId: ID!, $contactLimit: Int!) {
        uiapi {
            query {
                Account(where: { Id: { eq: $accountId } }, first: 1) {
                    edges {
                        node {
                            Id
                            Name { value }
                            Industry { value }
                            Contacts(first: $contactLimit, orderBy: { Name: { order: ASC } }) {
                                edges {
                                    node {
                                        Id
                                        Name { value }
                                        Email { value }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
`;

export default class AccountContactsGraphql extends LightningElement {
    @api recordId;
    contactLimit = 25;
    graphResult;

    @wire(graphql, {
        query: ACCOUNT_CONTACTS_QUERY,
        variables: '$variables'
    })
    wiredGraphql(result) {
        this.graphResult = result;
    }

    get variables() {
        return this.recordId
            ? { accountId: this.recordId, contactLimit: this.contactLimit }
            : undefined;
    }

    get isLoading() {
        return !this.graphResult?.data && !this.graphResult?.errors;
    }

    get errors() {
        return this.graphResult?.errors || [];
    }

    get hasErrors() {
        return this.errors.length > 0;
    }

    get account() {
        return this.graphResult?.data?.uiapi?.query?.Account?.edges?.[0]?.node;
    }

    get accountName() {
        return this.account?.Name?.value || '';
    }

    get industry() {
        return this.account?.Industry?.value || 'No industry';
    }

    get contacts() {
        return (this.account?.Contacts?.edges || []).map(({ node }) => ({
            id: node.Id,
            name: node.Name?.value,
            email: node.Email?.value
        }));
    }

    get hasContacts() {
        return this.contacts.length > 0;
    }

    async refresh() {
        if (this.graphResult) {
            await refreshGraphQL(this.graphResult);
        }
    }
}
```

`accountContactsGraphql.html`

```html
<template>
    <lightning-card title="Account Contacts">
        <template lwc:if={isLoading}>
            <lightning-spinner alternative-text="Loading account contacts"></lightning-spinner>
        </template>

        <template lwc:elseif={hasErrors}>
            <div class="slds-p-around_medium slds-text-color_error">
                Unable to load account contacts.
            </div>
        </template>

        <template lwc:else>
            <div class="slds-p-horizontal_medium">
                <h2 class="slds-text-heading_small">{accountName}</h2>
                <p class="slds-text-color_weak">{industry}</p>
            </div>

            <template lwc:if={hasContacts}>
                <template for:each={contacts} for:item="contact">
                    <div key={contact.id} class="slds-p-horizontal_medium slds-p-vertical_small">
                        <p>{contact.name}</p>
                        <p class="slds-text-color_weak">{contact.email}</p>
                    </div>
                </template>
            </template>

            <template lwc:else>
                <div class="slds-p-around_medium slds-text-color_weak">No contacts found.</div>
            </template>

            <div class="slds-p-around_medium">
                <lightning-button label="Refresh" onclick={refresh}></lightning-button>
            </div>
        </template>
    </lightning-card>
</template>
```

## 2. GraphQL query and variables

- Query uses UI API GraphQL so field values are returned as `FieldValue.value`.
- Variables are `{ accountId: recordId, contactLimit: 25 }`.
- Contact pagination should use `first` plus cursor fields (`pageInfo`, `endCursor`) when lists can exceed the first page.

## 3. Error, loading, and refresh handling

- Loading is true until either `data` or `errors` is present.
- Errors are represented by the GraphQL `errors` array, not only a single `error` object.
- `refreshGraphQL(this.graphResult)` refreshes the existing wire result.
- Keep the previous successful data visible during manual refresh if UX requires a less jumpy experience.

## 4. Adapter comparison and selection criteria

| Option | Best for | Tradeoff |
|---|---|---|
| `lightning/graphql` | Rich desktop queries, dynamic variables, multiple objects in one request | Not the right first choice when Mobile Offline is mandatory. |
| UI API wire adapters (`getRecord`, `getRelatedListRecords`) | Standard record pages, strong LDS behavior, simple related data | Multiple wires may be needed for complex shapes. |
| Apex | Complex business logic, non-UI API data, custom security decisions | Must implement CRUD/FLS/sharing and caching manually. |

## 5. Mobile Offline guidance

If Mobile Offline is mandatory, prefer LDS/UI API supported offline paths or `lightning/uiGraphQLApi` where supported by the mobile offline runtime. Do not use `lightning/graphql` v2 as the only data access path for offline-critical screens unless Salesforce mobile offline support is verified for the target release and feature set.

## 6. Jest test outline

- Mock the GraphQL wire with account and contact edges and assert rendered rows.
- Emit an empty Contacts edge list and assert the empty state.
- Emit GraphQL `errors` and assert the error state.
- Verify `variables` changes when `recordId` changes.
- Mock `refreshGraphQL` and assert the refresh button calls it with the stored wire result.
