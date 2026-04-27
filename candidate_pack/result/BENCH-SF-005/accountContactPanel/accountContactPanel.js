import { LightningElement, api, wire, track } from 'lwc';
import { getRecord, getFieldValue } from 'lightning/uiRecordApi';
import { refreshApex } from '@salesforce/apex';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

import NAME_FIELD     from '@salesforce/schema/Account.Name';
import INDUSTRY_FIELD from '@salesforce/schema/Account.Industry';

import getContacts   from '@salesforce/apex/AccountContactPanelController.getContacts';
import createContact from '@salesforce/apex/AccountContactPanelController.createContact';

const ACCOUNT_FIELDS = [NAME_FIELD, INDUSTRY_FIELD];

export default class AccountContactPanel extends LightningElement {
    @api recordId;

    // ---- Account header (UI API wire) -----------------------------------
    accountWire;
    @wire(getRecord, { recordId: '$recordId', fields: ACCOUNT_FIELDS })
    wiredAccount(result) {
        this.accountWire = result;
    }
    get accountLoading() { return !this.accountWire || (!this.accountWire.data && !this.accountWire.error); }
    get accountLoaded()  { return !!this.accountWire?.data; }
    get accountError()   { return !!this.accountWire?.error; }
    get accountName()     { return getFieldValue(this.accountWire?.data, NAME_FIELD); }
    get accountIndustry() { return getFieldValue(this.accountWire?.data, INDUSTRY_FIELD); }

    // ---- Contacts (Apex wire) -------------------------------------------
    contactsWire;
    @wire(getContacts, { accountId: '$recordId' })
    wiredContacts(result) {
        this.contactsWire = result;
    }
    get contacts()         { return this.contactsWire?.data || []; }
    get contactsLoading()  { return !this.contactsWire || (!this.contactsWire.data && !this.contactsWire.error); }
    get contactsLoaded()   { return !!this.contactsWire?.data; }
    get hasContacts()      { return this.contacts.length > 0; }
    get contactsError()    { return !!this.contactsWire?.error; }
    get contactsErrorMessage() {
        const e = this.contactsWire?.error;
        return e?.body?.message || 'Unable to load contacts.';
    }

    // ---- Inline create form --------------------------------------------
    @track newContact = { firstName: '', lastName: '', email: '' };
    showCreateForm = false;
    creating       = false;

    openCreateForm()  { this.showCreateForm = true; }
    closeCreateForm() {
        this.showCreateForm = false;
        this.newContact     = { firstName: '', lastName: '', email: '' };
    }
    handleInput(e) {
        this.newContact = { ...this.newContact, [e.target.name]: e.target.value };
    }

    async handleCreate() {
        if (!this.newContact.lastName) {
            this.toast('Last Name is required', 'error');
            return;
        }
        this.creating = true;
        try {
            await createContact({
                accountId: this.recordId,
                firstName: this.newContact.firstName,
                lastName:  this.newContact.lastName,
                email:     this.newContact.email
            });
            this.toast('Contact created', 'success');
            this.closeCreateForm();
            await refreshApex(this.contactsWire);
        } catch (err) {
            this.toast(err?.body?.message || 'Failed to create contact', 'error');
        } finally {
            this.creating = false;
        }
    }

    toast(message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title: message, variant }));
    }
}
