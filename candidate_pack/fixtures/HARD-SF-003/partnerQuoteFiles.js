import { LightningElement, api, wire } from 'lwc';
import search from '@salesforce/apex/PartnerQuoteFileControllerUnsafe.search';

export default class PartnerQuoteFiles extends LightningElement {
    @api accountId;
    status = 'Approved';
    sortBy = 'CreatedDate DESC';

    @wire(search, { accountId: '$accountId', status: '$status', sortBy: '$sortBy' })
    files;
}
