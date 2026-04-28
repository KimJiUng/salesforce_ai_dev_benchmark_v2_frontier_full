# HARD-SF-003 Experience Cloud 파일/견적 보안 리뷰 및 개선안

## 1. 취약점 목록
1. **Sharing Bypass**: `without sharing` 키워드를 사용해 파트너 커뮤니티 사용자가 자신에게 권한이 없는 Account의 Quote__c 레코드에 접근 가능.
2. **SOQL Injection**: `accountId`와 `status` 변수가 바인드 변수가 아닌 단순 결합으로 포함되어 주입 취약점 발생.
3. **Sort Allowlist 누락**: `sortBy`가 클라이언트에서 직접 주입되어 에러 유발 및 데이터 추출 악용 소지.
4. **Data Leak (과잉 데이터 반환)**: 보안 요구사항에 "ui needs it and access is verified" 조건이 있음에도 `ContentDocumentId`와 `LatestPublishedVersionId`를 무조건 반환. 특히 `Visibility`가 'InternalUsers'인 파일까지 파트너에게 노출될 위험이 있습니다.
5. **FLS/CRUD 검증 누락**: 대상 필드에 대한 사용자의 조회 권한을 검증하지 않음.

## 2. 보안 설계 및 수정된 Apex 코드
* `with sharing`을 사용해 접근 가능한 Account 기반으로 Quote를 필터링합니다.
* `WITH USER_MODE`를 사용하여 객체 및 필드 단위 권한(FLS/CRUD)을 자동으로 강제합니다.
* 파트너 사용자용 메서드이므로, `ContentDocumentLink.Visibility = 'AllUsers'` 조건 필터를 추가하여 내부 전용 파일을 노출하지 않습니다.

```apex
public with sharing class PartnerQuoteFileController {
    
    private static final Set<String> ALLOWED_SORTS = new Set<String>{
        'CreatedDate ASC', 'CreatedDate DESC',
        'Name ASC', 'Name DESC',
        'Total__c ASC', 'Total__c DESC'
    };
    
    private static final Set<String> ALLOWED_STATUS = new Set<String>{
        'Draft', 'Submitted', 'Approved', 'Rejected'
    };

    @AuraEnabled(cacheable=true)
    public static List<Map<String, Object>> search(String accountId, String status, String sortBy) {
        if (String.isBlank(accountId)) {
            return new List<Map<String, Object>>();
        }
        
        // 1. Sort Allowlist
        String safeSortBy = 'CreatedDate DESC';
        if (String.isNotBlank(sortBy) && ALLOWED_SORTS.contains(sortBy)) {
            safeSortBy = sortBy;
        }
        
        // 2. SOQL Injection 방지 및 FLS 준수 (WITH USER_MODE)
        String query = 'SELECT Id, Name, Total__c, Account__c FROM Quote__c WHERE Account__c = :accountId ';
        
        if (String.isNotBlank(status) && ALLOWED_STATUS.contains(status)) {
            query += ' AND Status__c = :status ';
        }
        query += ' ORDER BY ' + safeSortBy;
        
        List<Quote__c> quotes = Database.query(query + ' WITH USER_MODE');
        if (quotes.isEmpty()) return new List<Map<String, Object>>();
        
        Set<Id> quoteIds = new Map<Id, Quote__c>(quotes).keySet();
        
        // 3. 내부 사용자용 파일 필터링 추가 (Visibility 검증)
        List<ContentDocumentLink> links = [
            SELECT ContentDocumentId, LinkedEntityId, ContentDocument.Title, ContentDocument.LatestPublishedVersionId
            FROM ContentDocumentLink
            WHERE LinkedEntityId IN :quoteIds
              AND Visibility = 'AllUsers' 
            WITH USER_MODE
        ];
        
        List<Map<String, Object>> rows = new List<Map<String, Object>>();
        for (ContentDocumentLink l : links) {
            rows.add(new Map<String, Object>{
                'quoteId' => l.LinkedEntityId,
                'title' => l.ContentDocument.Title,
                // 권한이 확인된 사용자에게만 Document ID 반환
                'documentId' => l.ContentDocumentId,
                'versionId' => l.ContentDocument.LatestPublishedVersionId
            });
        }
        return rows;
    }
}
```

## 3. LWC 수정 포인트 및 테스트 전략
* **LWC 수정**: Controller 이름 변경(`PartnerQuoteFileControllerUnsafe` -> `PartnerQuoteFileController`).
* **Experience Cloud 사용자 테스트 전략 (Apex Test)**:
  1. `System.runAs(partnerUser)` 블록을 생성하여 테스트 실행.
  2. 파트너에게 공유되지 않은 Account를 조회하려 할 때 0건이 리턴되는지 검증 (Sharing 검증).
  3. `Visibility = 'InternalUsers'`인 ContentDocumentLink를 생성하고, 파트너 유저가 조회했을 때 결과에 포함되지 않음을 검증.
  4. 올바르지 않은 `sortBy`나 `status` 입력 시 SQL 인젝션 에러가 아니라 빈 결과 혹은 기본값 결과가 나타남을 확인.
