public inherited sharing class ContactSearchController {
    private static final Set<String> ALLOWED_SORTS = new Set<String>{
        'LastName', 'FirstName', 'Email', 'CreatedDate'
    };

    @AuraEnabled(cacheable=true)
    public static List<Contact> search(String term, String sortBy) {
        try {
            // 빈 검색어 방어 (불필요한 전체 쿼리 방지)
            if (String.isBlank(term)) {
                return new List<Contact>();
            }

            // 허용된 정렬 필드만 사용, 없거나 잘못되면 기본값 LastName
            String safeSortBy = 'LastName';
            if (String.isNotBlank(sortBy) && ALLOWED_SORTS.contains(sortBy)) {
                safeSortBy = sortBy;
            } else if (String.isNotBlank(sortBy)) {
                // 요구된 필드 이외의 값이면 LWC에 에러 반환
                throw new IllegalArgumentException('Invalid sort field');
            }

            // SOQL Injection 방어를 위한 바인드 변수 활용
            String likeTerm = '%' + term + '%';
            
            // WITH USER_MODE를 통해 현재 사용자의 객체(CRUD) 및 필드(FLS) 권한 자동 검증
            String query = 'SELECT Id, FirstName, LastName, Email FROM Contact ' +
                           'WHERE Name LIKE :likeTerm ' +
                           'ORDER BY ' + safeSortBy + ' LIMIT 50';
            
            return Database.query(query + ' WITH USER_MODE');
            
        } catch (Exception e) {
            // LWC에서 처리 가능한 에러 형태로 변환
            throw new AuraHandledException(e.getMessage());
        }
    }
}
