import { createElement } from 'lwc';
import OpportunityTable from 'c/opportunityTable';
import getOpenOpportunities from '@salesforce/apex/OpportunityTableController.getOpenOpportunities';

jest.mock(
    '@salesforce/apex/OpportunityTableController.getOpenOpportunities',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return {
            default: createApexTestWireAdapter(jest.fn())
        };
    },
    { virtual: true }
);

const mockData = require('./data/mockGetOpenOpportunities.json');

describe('c-opportunity-table', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    async function flushPromises() {
        return Promise.resolve();
    }

    it('renders datatable when data is returned', async () => {
        const element = createElement('c-opportunity-table', {
            is: OpportunityTable
        });
        document.body.appendChild(element);

        getOpenOpportunities.emit(mockData);
        await flushPromises();

        const datatable = element.shadowRoot.querySelector('lightning-datatable');
        expect(datatable).not.toBeNull();
        expect(datatable.data.length).toBe(2);
        expect(datatable.data[0].Name).toBe('Edge SLA');
    });

    it('renders empty message when empty array is returned', async () => {
        const element = createElement('c-opportunity-table', {
            is: OpportunityTable
        });
        document.body.appendChild(element);

        getOpenOpportunities.emit([]);
        await flushPromises();

        const emptyDiv = element.shadowRoot.querySelector('.empty');
        expect(emptyDiv).not.toBeNull();
        expect(emptyDiv.textContent).toBe('No open opportunities');
        
        const datatable = element.shadowRoot.querySelector('lightning-datatable');
        expect(datatable).toBeNull();
    });

    it('renders error message when error occurs', async () => {
        const element = createElement('c-opportunity-table', {
            is: OpportunityTable
        });
        document.body.appendChild(element);

        getOpenOpportunities.error();
        await flushPromises();

        const errorDiv = element.shadowRoot.querySelector('.error');
        expect(errorDiv).not.toBeNull();
        expect(errorDiv.textContent).toBe('Unable to load opportunities');
    });
});
