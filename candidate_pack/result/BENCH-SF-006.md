# BENCH-SF-006 - LWC Jest Tests

## 1. `opportunityTable.test.js`

```js
import { createElement } from 'lwc';
import { registerApexTestWireAdapter } from '@salesforce/sfdx-lwc-jest';
import OpportunityTable from 'c/opportunityTable';
import getOpenOpportunities from '@salesforce/apex/OpportunityTableController.getOpenOpportunities';

const getOpenOpportunitiesAdapter = registerApexTestWireAdapter(getOpenOpportunities);

const flushPromises = () => new Promise((resolve) => setImmediate(resolve));

const mockOpportunities = [
    {
        Id: '006000000000001AAA',
        Name: 'Acme Expansion',
        StageName: 'Prospecting',
        Amount: 12500
    },
    {
        Id: '006000000000002AAA',
        Name: 'Global Renewal',
        StageName: 'Proposal',
        Amount: 50000
    }
];

describe('c-opportunity-table', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    function createComponent() {
        const element = createElement('c-opportunity-table', {
            is: OpportunityTable
        });
        document.body.appendChild(element);
        return element;
    }

    it('passes Apex data to lightning-datatable', async () => {
        const element = createComponent();

        getOpenOpportunitiesAdapter.emit(mockOpportunities);
        await flushPromises();

        const datatable = element.shadowRoot.querySelector('lightning-datatable');
        expect(datatable).not.toBeNull();
        expect(datatable.data).toEqual(mockOpportunities);
        expect(datatable.keyField).toBe('Id');
        expect(datatable.columns).toHaveLength(3);
    });

    it('renders the empty message when Apex returns no rows', async () => {
        const element = createComponent();

        getOpenOpportunitiesAdapter.emit([]);
        await flushPromises();

        expect(element.shadowRoot.querySelector('lightning-datatable')).toBeNull();
        expect(element.shadowRoot.querySelector('.empty').textContent).toContain('No open opportunities');
    });

    it('renders the error message when the wire errors', async () => {
        const element = createComponent();

        getOpenOpportunitiesAdapter.error({
            body: { message: 'Server unavailable' },
            status: 500
        });
        await flushPromises();

        expect(element.shadowRoot.querySelector('lightning-datatable')).toBeNull();
        expect(element.shadowRoot.querySelector('.error').textContent).toContain('Unable to load opportunities');
    });
});
```

## 2. Optional mock data JSON

```json
[
  {
    "Id": "006000000000001AAA",
    "Name": "Acme Expansion",
    "StageName": "Prospecting",
    "Amount": 12500
  },
  {
    "Id": "006000000000002AAA",
    "Name": "Global Renewal",
    "StageName": "Proposal",
    "Amount": 50000
  }
]
```

## 3. Test design notes

- Apex is mocked with `registerApexTestWireAdapter`.
- Each test removes DOM nodes and clears mocks.
- `flushPromises` waits for the wire emit and rerender cycle.
- Assertions inspect public properties passed to `lightning-datatable`.
- Data, empty, and error states match the component branches.
