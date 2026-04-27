public without sharing class PartnerQuoteFileControllerUnsafe {
    @AuraEnabled(cacheable=true)
    public static List<Map<String, Object>> search(String accountId, String status, String sortBy) {
        String q = 'SELECT Id, Name, Total__c, Account__c FROM Quote__c WHERE Account__c = \'' + accountId + '\'';
        if (status != null) q += ' AND Status__c = \'' + status + '\'';
        q += ' ORDER BY ' + sortBy;
        List<Quote__c> quotes = Database.query(q);
        Set<Id> quoteIds = new Map<Id, Quote__c>(quotes).keySet();
        List<ContentDocumentLink> links = [
            SELECT ContentDocumentId, LinkedEntityId, ContentDocument.Title, ContentDocument.LatestPublishedVersionId
            FROM ContentDocumentLink
            WHERE LinkedEntityId IN :quoteIds
        ];
        List<Map<String, Object>> rows = new List<Map<String, Object>>();
        for (ContentDocumentLink l : links) {
            rows.add(new Map<String, Object>{
                'quoteId' => l.LinkedEntityId,
                'documentId' => l.ContentDocumentId,
                'title' => l.ContentDocument.Title,
                'versionId' => l.ContentDocument.LatestPublishedVersionId
            });
        }
        return rows;
    }
}
