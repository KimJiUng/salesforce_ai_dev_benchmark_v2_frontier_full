import { LightningElement, wire } from 'lwc';
import getOpenOpportunities from '@salesforce/apex/OpportunityTableController.getOpenOpportunities';

const COLUMNS = [
    { label: 'Name', fieldName: 'Name' },
    { label: 'Stage', fieldName: 'StageName' },
    { label: 'Amount', fieldName: 'Amount', type: 'currency' }
];

export default class OpportunityTable extends LightningElement {
    columns = COLUMNS;

    @wire(getOpenOpportunities)
    opportunities;

    get rows() {
        return this.opportunities.data || [];
    }

    get hasRows() {
        return this.rows.length > 0;
    }

    get hasError() {
        return !!this.opportunities.error;
    }
}
