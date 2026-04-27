# HARD-SF-003 - Experience Cloud Quote File Security Refactor

## 1. Vulnerabilities

- `without sharing` bypasses partner record visibility.
- Dynamic SOQL concatenates `accountId`, `status`, and `sortBy`.
- No validation of Account access.
- No CRUD/FLS enforcement for `Quote__c` fields.
- ContentDocumentLink query can expose files for records the user should not see if Quote filtering is compromised.
- DTO returns `ContentDocumentId` and `LatestPublishedVersionId` without proving the UI needs them.
- LWC exposes arbitrary `status`/`sortBy` values directly to Apex.

## 2. Revised Apex

```apex
public inherited sharing class PartnerQuoteFileController {
    private static final Set<String> ALLOWED_STATUS = new Set<String>{
        'Draft', 'Submitted', 'Approved', 'Rejected'
    };
    private static final Set<String> ALLOWED_SORT_FIELDS = new Set<String>{
        'CreatedDate', 'Name', 'Total__c'
    };

    public class QuoteFileRow {
        @AuraEnabled public Id quoteId;
        @AuraEnabled public String quoteName;
        @AuraEnabled public Decimal total;
        @AuraEnabled public String status;
        @AuraEnabled public String fileTitle;
        @AuraEnabled public Id contentDocumentId;
    }

    @AuraEnabled(cacheable=true)
    public static List<QuoteFileRow> search(String accountId, String status, String sortBy) {
        try {
            Id safeAccountId = parseAccountId(accountId);
            String safeStatus = normalizeStatus(status);
            String orderBy = normalizeSort(sortBy);
            assertReadable();

            String queryText =
                'SELECT Id, Name, Total__c, Status__c ' +
                'FROM Quote__c ' +
                'WHERE Account__c = :safeAccountId ';
            if (safeStatus != null) {
                queryText += 'AND Status__c = :safeStatus ';
            }
            queryText += 'ORDER BY ' + orderBy + ' LIMIT 200';

            List<Quote__c> quotes = Database.query(queryText);
            quotes = (List<Quote__c>) Security.stripInaccessible(
                AccessType.READABLE,
                quotes
            ).getRecords();

            Set<Id> quoteIds = new Map<Id, Quote__c>(quotes).keySet();
            if (quoteIds.isEmpty()) {
                return new List<QuoteFileRow>();
            }

            Map<Id, Quote__c> quotesById = new Map<Id, Quote__c>(quotes);
            List<ContentDocumentLink> links = [
                SELECT ContentDocumentId, LinkedEntityId, ContentDocument.Title
                FROM ContentDocumentLink
                WHERE LinkedEntityId IN :quoteIds
                WITH USER_MODE
            ];

            List<QuoteFileRow> rows = new List<QuoteFileRow>();
            for (ContentDocumentLink link : links) {
                Quote__c q = quotesById.get(link.LinkedEntityId);
                if (q == null) {
                    continue;
                }

                QuoteFileRow row = new QuoteFileRow();
                row.quoteId = q.Id;
                row.quoteName = q.Name;
                row.total = q.Total__c;
                row.status = q.Status__c;
                row.fileTitle = link.ContentDocument.Title;
                row.contentDocumentId = link.ContentDocumentId;
                rows.add(row);
            }
            return rows;
        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            throw new AuraHandledException('Unable to load quote files.');
        }
    }

    private static Id parseAccountId(String accountId) {
        if (String.isBlank(accountId)) {
            throw new AuraHandledException('Account is required.');
        }
        try {
            Id parsed = (Id) accountId;
            if (parsed.getSObjectType() != Account.SObjectType) {
                throw new AuraHandledException('Invalid account.');
            }
            return parsed;
        } catch (Exception e) {
            throw new AuraHandledException('Invalid account.');
        }
    }

    private static String normalizeStatus(String status) {
        if (String.isBlank(status)) {
            return null;
        }
        String trimmed = status.trim();
        if (!ALLOWED_STATUS.contains(trimmed)) {
            throw new AuraHandledException('Invalid quote status.');
        }
        return trimmed;
    }

    private static String normalizeSort(String sortBy) {
        if (String.isBlank(sortBy)) {
            return 'CreatedDate DESC';
        }
        List<String> parts = sortBy.trim().split('\\s+');
        String fieldName = parts[0];
        String direction = parts.size() > 1 ? parts[1].toUpperCase() : 'ASC';
        if (!ALLOWED_SORT_FIELDS.contains(fieldName)) {
            throw new AuraHandledException('Invalid sort field.');
        }
        if (direction != 'ASC' && direction != 'DESC') {
            throw new AuraHandledException('Invalid sort direction.');
        }
        return fieldName + ' ' + direction + ' NULLS LAST';
    }

    private static void assertReadable() {
        if (!Schema.sObjectType.Quote__c.isAccessible()) {
            throw new AuraHandledException('No access to quotes.');
        }
        for (Schema.SObjectField fieldToken : new List<Schema.SObjectField>{
            Quote__c.Name,
            Quote__c.Total__c,
            Quote__c.Status__c,
            Quote__c.Account__c
        }) {
            if (!fieldToken.getDescribe().isAccessible()) {
                throw new AuraHandledException('No access to required quote fields.');
            }
        }
    }
}
```

## 3. LWC revision points

```js
import { LightningElement, api, wire } from 'lwc';
import search from '@salesforce/apex/PartnerQuoteFileController.search';

const STATUS_OPTIONS = ['Draft', 'Submitted', 'Approved', 'Rejected'];
const SORT_OPTIONS = ['CreatedDate DESC', 'CreatedDate ASC', 'Name ASC', 'Name DESC', 'Total__c ASC', 'Total__c DESC'];

export default class PartnerQuoteFiles extends LightningElement {
    @api accountId;
    status = 'Approved';
    sortBy = 'CreatedDate DESC';

    get safeStatus() {
        return STATUS_OPTIONS.includes(this.status) ? this.status : 'Approved';
    }

    get safeSortBy() {
        return SORT_OPTIONS.includes(this.sortBy) ? this.sortBy : 'CreatedDate DESC';
    }

    @wire(search, {
        accountId: '$accountId',
        status: '$safeStatus',
        sortBy: '$safeSortBy'
    })
    files;
}
```

The LWC should render only `quoteName`, `total`, `status`, and `fileTitle`. If file navigation is required, use `NavigationMixin` with the returned `contentDocumentId`; otherwise remove that field from the DTO.

## 4. Test outline

- Partner user with Account access sees only Quote files for that Account.
- Partner user without Account access receives no rows because `inherited sharing` and query sharing apply.
- Invalid `accountId`, `status`, and `sortBy` return `AuraHandledException`.
- Malicious sort such as `Name DESC LIMIT 500` is rejected.
- CRUD/FLS negative tests can be covered with permission-set based integration tests where available.

## 5. Security review explanation

- `inherited sharing` respects the Experience Cloud calling context.
- `WITH USER_MODE` is used for ContentDocumentLink to enforce user-mode access where supported.
- Describe checks and `stripInaccessible` protect object/field permissions.
- Dynamic SOQL contains only allowlisted field/direction fragments; all values are bound.
- DTO follows least-data principles and avoids LatestPublishedVersionId exposure.
