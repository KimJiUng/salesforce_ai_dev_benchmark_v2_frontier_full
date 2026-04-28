import { LightningElement, api, wire } from 'lwc';
import { createRecord } from 'lightning/uiRecordApi';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import getAccountWithContacts from '@salesforce/apex/AccountContactController.getAccountWithContacts';
import CONTACT_OBJECT from '@salesforce/schema/Contact';
import FIRST_NAME_FIELD from '@salesforce/schema/Contact.FirstName';
import LAST_NAME_FIELD from '@salesforce/schema/Contact.LastName';
import EMAIL_FIELD from '@salesforce/schema/Contact.Email';
import ACCOUNT_ID_FIELD from '@salesforce/schema/Contact.AccountId';

export default class AccountContactPanel extends LightningElement {
    @api recordId;
    
    accountData;
    wiredAccountResult;
    error;
    isLoading = false;
    
    firstName = '';
    lastName = '';
    email = '';

    @wire(getAccountWithContacts, { accountId: '$recordId' })
    wiredAccount(result) {
        this.wiredAccountResult = result;
        if (result.data) {
            this.accountData = result.data;
            this.error = undefined;
        } else if (result.error) {
            this.error = result.error.body ? result.error.body.message : 'Unknown error';
            this.accountData = undefined;
        }
    }

    get account() {
        return this.accountData;
    }

    get hasContacts() {
        return this.accountData && this.accountData.Contacts && this.accountData.Contacts.length > 0;
    }

    get contacts() {
        return this.hasContacts ? this.accountData.Contacts : [];
    }

    handleInputChange(event) {
        const field = event.target.dataset.field;
        if (field === 'firstName') this.firstName = event.target.value;
        if (field === 'lastName') this.lastName = event.target.value;
        if (field === 'email') this.email = event.target.value;
    }

    async handleCreateContact() {
        if (!this.lastName) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Error',
                message: 'Last Name is required',
                variant: 'error'
            }));
            return;
        }

        this.isLoading = true;
        const fields = {};
        fields[FIRST_NAME_FIELD.fieldApiName] = this.firstName;
        fields[LAST_NAME_FIELD.fieldApiName] = this.lastName;
        fields[EMAIL_FIELD.fieldApiName] = this.email;
        fields[ACCOUNT_ID_FIELD.fieldApiName] = this.recordId;

        const recordInput = { apiName: CONTACT_OBJECT.objectApiName, fields };

        try {
            await createRecord(recordInput);
            this.dispatchEvent(new ShowToastEvent({
                title: 'Success',
                message: 'Contact created',
                variant: 'success'
            }));
            
            this.firstName = '';
            this.lastName = '';
            this.email = '';
            
            await refreshApex(this.wiredAccountResult);
        } catch (error) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Error creating contact',
                message: error.body ? error.body.message : error.message,
                variant: 'error'
            }));
        } finally {
            this.isLoading = false;
        }
    }
}
