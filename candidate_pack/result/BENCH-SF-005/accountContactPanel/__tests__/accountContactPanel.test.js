/* eslint-disable @lwc/lwc/no-async-operation */
import { createElement } from 'lwc';
import AccountContactPanel from 'c/accountContactPanel';
import { getRecord } from 'lightning/uiRecordApi';
import getContacts   from '@salesforce/apex/AccountContactPanelController.getContacts';
import createContact from '@salesforce/apex/AccountContactPanelController.createContact';

// Mock Apex methods.
jest.mock('@salesforce/apex/AccountContactPanelController.getContacts',
    () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AccountContactPanelController.createContact',
    () => ({ default: jest.fn() }), { virtual: true });

const mockAccount = require('./data/account.json');
const mockContacts = require('./data/contacts.json');

function flush() { return Promise.resolve(); }

describe('c-account-contact-panel', () => {
    afterEach(() => {
        document.body.innerHTML = '';
        jest.clearAllMocks();
    });

    function mount(recordId = '001000000000001') {
        const el = createElement('c-account-contact-panel', { is: AccountContactPanel });
        el.recordId = recordId;
        document.body.appendChild(el);
        return el;
    }

    it('renders account fields and contact rows when data loads', async () => {
        const el = mount();

        // Emit account data through @wire
        getRecord.emit(mockAccount);
        // Emit Apex contacts
        getContacts.emit(mockContacts);

        await flush(); await flush();

        const text = el.shadowRoot.textContent;
        expect(text).toContain('Acme');
        expect(text).toContain('Technology');
        const rows = el.shadowRoot.querySelectorAll('tbody tr');
        expect(rows).toHaveLength(2);
    });

    it('shows empty message when contacts list is []', async () => {
        const el = mount();
        getRecord.emit(mockAccount);
        getContacts.emit([]);
        await flush(); await flush();
        expect(el.shadowRoot.textContent).toContain('No contacts found');
    });

    it('shows error UI when getContacts fails', async () => {
        const el = mount();
        getRecord.emit(mockAccount);
        getContacts.error({ body: { message: 'boom' } });
        await flush(); await flush();
        expect(el.shadowRoot.textContent).toContain('boom');
    });

    it('creates a new contact and refreshes the wire', async () => {
        createContact.mockResolvedValue('003000000000999');
        const el = mount();
        getRecord.emit(mockAccount);
        getContacts.emit(mockContacts);
        await flush();

        // Open form
        el.shadowRoot.querySelector('lightning-button').click();
        await flush();

        const inputs = el.shadowRoot.querySelectorAll('lightning-input');
        // populate lastName (required)
        inputs[1].dispatchEvent(new CustomEvent('change', {
            detail: { value: 'Tester' }, bubbles: false
        }));
        // wire-mock: simulate input.target.name
        inputs.forEach((inp, idx) => {
            inp.name = ['firstName', 'lastName', 'email'][idx];
        });

        // Click "Save"
        const saveBtn = el.shadowRoot.querySelectorAll('lightning-button')[1];
        saveBtn.click();
        await flush(); await flush();

        expect(createContact).toHaveBeenCalled();
    });
});
