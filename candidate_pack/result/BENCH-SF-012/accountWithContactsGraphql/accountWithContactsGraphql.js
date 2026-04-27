import { LightningElement, api, wire } from 'lwc';
import { gql, graphql, refreshGraphQL } from 'lightning/uiGraphQLApi';

const PAGE_SIZE = 25;

export default class AccountWithContactsGraphql extends LightningElement {
    @api recordId;

    afterCursor;     // null on first page
    error;
    accountName;
    accountIndustry;
    contacts = [];
    loading  = true;

    /**
     * One round-trip pulls Account header + the first page of related Contacts.
     * `variables` is a getter so changing `recordId` / `afterCursor` re-fires the wire.
     */
    @wire(graphql, {
        query: gql`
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
                                        edges {
                                            node {
                                                Id
                                                Name { value }
                                                Email { value }
                                            }
                                        }
                                        pageInfo { hasNextPage endCursor }
                                        totalCount
                                    }
                                }
                            }
                        }
                    }
                }
            }
        `,
        variables: '$queryVariables'
    })
    wiredQuery(result) {
        this._wired = result;
        const { data, errors } = result;
        if (errors) {
            this.error   = (errors[0] && errors[0].message) || 'GraphQL error';
            this.loading = false;
            return;
        }
        if (!data) return;

        const acctEdge = data.uiapi.query.Account.edges[0];
        if (!acctEdge) {
            this.error = 'Account not found.';
            this.loading = false;
            return;
        }
        const a = acctEdge.node;
        this.accountName     = a.Name?.value;
        this.accountIndustry = a.Industry?.value;
        const c = a.Contacts;
        // Append for pagination, replace on first page.
        if (this.afterCursor) {
            this.contacts = this.contacts.concat(c.edges.map(e => mapContact(e.node)));
        } else {
            this.contacts = c.edges.map(e => mapContact(e.node));
        }
        this._hasNext   = c.pageInfo.hasNextPage;
        this._endCursor = c.pageInfo.endCursor;
        this.loading    = false;
    }

    get queryVariables() {
        return {
            recordId: this.recordId,
            first:    PAGE_SIZE,
            after:    this.afterCursor || null
        };
    }

    get hasNext() { return !!this._hasNext; }
    get hasContacts() { return this.contacts && this.contacts.length > 0; }

    handleLoadMore() {
        if (this._hasNext) {
            this.afterCursor = this._endCursor;
        }
    }

    async handleRefresh() {
        this.loading = true;
        this.afterCursor = null;
        try {
            await refreshGraphQL(this._wired);
        } catch (e) {
            this.error = (e && e.message) || 'Refresh failed';
        } finally {
            this.loading = false;
        }
    }
}

function mapContact(n) {
    return {
        Id:    n.Id,
        Name:  n.Name?.value,
        Email: n.Email?.value
    };
}
