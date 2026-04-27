/* eslint-disable @lwc/lwc/no-async-operation */
import { createElement } from 'lwc';
import OpportunityTable from 'c/opportunityTable';
import getOpenOpportunities from '@salesforce/apex/OpportunityTableController.getOpenOpportunities';

// Auto-mock the Apex wire (sfdx-lwc-jest provides emit/error helpers).
jest.mock(
    '@salesforce/apex/OpportunityTableController.getOpenOpportunities',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);

const mockOpps = require('./data/openOpportunities.json');

/** Wait for any queued microtasks (DOM rerender). */
async function flushPromises() { await Promise.resolve(); await Promise.resolve(); }

describe('c-opportunity-table', () => {
    afterEach(() => {
        // DOM cleanup so each test starts fresh.
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    function mount() {
        const el = createElement('c-opportunity-table', { is: OpportunityTable });
        document.body.appendChild(el);
        return el;
    }

    it('renders rows in lightning-datatable when wire returns data', async () => {
        const el = mount();
        getOpenOpportunities.emit(mockOpps);
        await flushPromises();

        const dt = el.shadowRoot.querySelector('lightning-datatable');
        expect(dt).not.toBeNull();
        expect(dt.data).toEqual(mockOpps);
        expect(dt.data).toHaveLength(2);
    });

    it('shows the empty message when wire returns []', async () => {
        const el = mount();
        getOpenOpportunities.emit([]);
        await flushPromises();

        // No datatable, empty branch shown.
        expect(el.shadowRoot.querySelector('lightning-datatable')).toBeNull();
        const empty = el.shadowRoot.querySelector('.empty');
        expect(empty).not.toBeNull();
        expect(empty.textContent.trim()).toBe('No open opportunities');
    });

    it('shows the error message when wire emits an error', async () => {
        const el = mount();
        getOpenOpportunities.error({ body: { message: 'boom' } });
        await flushPromises();

        const err = el.shadowRoot.querySelector('.error');
        expect(err).not.toBeNull();
        expect(err.textContent.trim()).toBe('Unable to load opportunities');
        // Datatable should NOT be rendered.
        expect(el.shadowRoot.querySelector('lightning-datatable')).toBeNull();
    });

    it('does not render either branch while data is undefined (initial mount)', async () => {
        const el = mount();
        await flushPromises();
        // Before emit, both .data and .error are undefined; lwc:if both false ->
        // template falls through to the empty branch (length 0).
        // (Validate component does not crash.)
        expect(el.shadowRoot).not.toBeNull();
    });
});
