# BENCH-SF-005 - LWC Account Contact Panel

## 1. `accountContactPanel.html`

```html
<template>
    <lightning-card title="Account Contacts" icon-name="standard:contact">
        <template lwc:if={isLoading}>
            <lightning-spinner alternative-text="Loading account contacts"></lightning-spinner>
        </template>

        <template lwc:if={errorMessage}>
            <div class="slds-p-around_medium slds-text-color_error">{errorMessage}</div>
        </template>

        <template lwc:else>
            <div class="slds-p-horizontal_medium slds-p-bottom_small">
                <p class="slds-text-heading_small">{accountName}</p>
                <p class="slds-text-body_small slds-text-color_weak">{industry}</p>
            </div>

            <template lwc:if={hasContacts}>
                <lightning-datatable
                    key-field="id"
                    data={contacts}
                    columns={columns}
                    hide-checkbox-column>
                </lightning-datatable>
            </template>

            <template lwc:else>
                <div class="slds-p-around_medium slds-text-color_weak">
                    No contacts are related to this account yet.
                </div>
            </template>

            <div class="slds-p-around_medium">
                <lightning-button
                    label="New Contact"
                    variant="brand"
                    onclick={showForm}>
                </lightning-button>
            </div>

            <template lwc:if={isFormVisible}>
                <div class="slds-p-horizontal_medium slds-p-bottom_medium">
                    <lightning-input label="First Name" value={firstName} onchange={handleFirstName}></lightning-input>
                    <lightning-input label="Last Name" value={lastName} required onchange={handleLastName}></lightning-input>
                    <lightning-input type="email" label="Email" value={email} onchange={handleEmail}></lightning-input>
                    <div class="slds-m-top_small">
                        <lightning-button label="Cancel" onclick={hideForm}></lightning-button>
                        <lightning-button
                            class="slds-m-left_small"
                            label="Create"
                            variant="brand"
                            disabled={isCreateDisabled}
                            onclick={createContactRecord}>
                        </lightning-button>
                    </div>
                </div>
            </template>
        </template>
    </lightning-card>
</template>
```

## 2. `accountContactPanel.js`

```js
import { LightningElement, api, wire } from 'lwc';
import { getRecord, createRecord } from 'lightning/uiRecordApi';
import { getRelatedListRecords } from 'lightning/uiRelatedListApi';
import { refreshApex } from '@salesforce/apex';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

const ACCOUNT_FIELDS = ['Account.Name', 'Account.Industry'];
const CONTACT_FIELDS = ['Contact.Name', 'Contact.Email', 'Contact.Phone'];
const COLUMNS = [
    { label: 'Name', fieldName: 'name' },
    { label: 'Email', fieldName: 'email', type: 'email' },
    { label: 'Phone', fieldName: 'phone', type: 'phone' }
];

export default class AccountContactPanel extends LightningElement {
    @api recordId;

    columns = COLUMNS;
    firstName = '';
    lastName = '';
    email = '';
    isFormVisible = false;
    isCreating = false;
    accountWire;
    contactsWire;

    @wire(getRecord, { recordId: '$recordId', fields: ACCOUNT_FIELDS })
    wiredAccount(value) {
        this.accountWire = value;
    }

    @wire(getRelatedListRecords, {
        parentRecordId: '$recordId',
        relatedListId: 'Contacts',
        fields: CONTACT_FIELDS,
        sortBy: ['Contact.Name']
    })
    wiredContacts(value) {
        this.contactsWire = value;
    }

    get accountName() {
        return this.accountWire?.data?.fields?.Name?.value || '';
    }

    get industry() {
        return this.accountWire?.data?.fields?.Industry?.displayValue ||
            this.accountWire?.data?.fields?.Industry?.value ||
            'No industry';
    }

    get contacts() {
        return (this.contactsWire?.data?.records || []).map((record) => ({
            id: record.id,
            name: record.fields.Name?.value,
            email: record.fields.Email?.value,
            phone: record.fields.Phone?.value
        }));
    }

    get hasContacts() {
        return this.contacts.length > 0;
    }

    get isLoading() {
        return (!this.accountWire?.data && !this.accountWire?.error) ||
            (!this.contactsWire?.data && !this.contactsWire?.error) ||
            this.isCreating;
    }

    get errorMessage() {
        const error = this.accountWire?.error || this.contactsWire?.error;
        if (!error) {
            return '';
        }
        return error.body?.message || 'Unable to load account contacts.';
    }

    get isCreateDisabled() {
        return this.isCreating || !this.lastName;
    }

    showForm() {
        this.isFormVisible = true;
    }

    hideForm() {
        this.isFormVisible = false;
        this.firstName = '';
        this.lastName = '';
        this.email = '';
    }

    handleFirstName(event) {
        this.firstName = event.target.value;
    }

    handleLastName(event) {
        this.lastName = event.target.value;
    }

    handleEmail(event) {
        this.email = event.target.value;
    }

    async createContactRecord() {
        this.isCreating = true;
        try {
            await createRecord({
                apiName: 'Contact',
                fields: {
                    AccountId: this.recordId,
                    FirstName: this.firstName,
                    LastName: this.lastName,
                    Email: this.email
                }
            });
            this.dispatchEvent(new ShowToastEvent({
                title: 'Contact created',
                message: 'The contact list has been refreshed.',
                variant: 'success'
            }));
            this.hideForm();
            await refreshApex(this.contactsWire);
        } catch (error) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Unable to create contact',
                message: error.body?.message || 'Check your input and try again.',
                variant: 'error'
            }));
        } finally {
            this.isCreating = false;
        }
    }
}
```

## 3. Apex controller

No Apex controller is required for the primary path. `getRecord`, `getRelatedListRecords`, and `createRecord` use UI API, which respects sharing, CRUD, FLS, layouts, and LDS caching. Apex would be justified only if the list required cross-object aggregation, server-side enrichment, or non-UI API filters.

## 4. Jest scenarios

- Account and related Contacts wire data render Account name, industry, and datatable rows.
- Empty related list renders the empty state.
- Account or Contacts wire error renders the error state.
- Clicking `New Contact`, entering values, and saving calls `createRecord`, refreshes the wire, resets the form, and shows a success toast.
- `createRecord` rejection shows an error toast and leaves the form available for correction.

## 5. Wire/imperative choice

Reads are wire-based because they are cacheable and automatically reactive to `recordId`. Create is imperative because it is a user command with explicit input, error handling, toast feedback, and a follow-up `refreshApex`.
