/**
 * ContactSearchController — LWC용 Contact 검색.
 *
 * 요구사항(task_context.md) 충실 구현:
 *  - SOQL injection 방어: bind + sortBy allow-list (Map 매핑)
 *  - sort: LastName | FirstName | Email | CreatedDate (+ 방향 ASC|DESC)
 *  - sharing: with sharing
 *  - object/field-level security: WITH USER_MODE + Database.queryWithBinds(..., USER_MODE)
 *  - DTO: Id, FirstName, LastName, Email만 반환 (Contact SObject 직접 노출 X)
 *  - cacheable=true
 *  - LWC-friendly error: AuraHandledException(short msg) — 자세한 정보는 server log
 */
public with sharing class ContactSearchController {

    // 사용자 입력은 토큰만 매핑되어 SOQL 문자열에 합쳐진다 (injection 방어 핵심)
    private static final Map<String, String> SORT_FIELDS = new Map<String, String>{
        'LastName'    => 'LastName',
        'FirstName'   => 'FirstName',
        'Email'       => 'Email',
        'CreatedDate' => 'CreatedDate'
    };
    private static final Set<String> SORT_DIRS = new Set<String>{'ASC','DESC'};
    private static final Integer MAX_TERM_LEN = 80;
    private static final Integer LIMIT_ROWS    = 50;

    @AuraEnabled(cacheable=true)
    public static List<ContactDTO> search(String term, String sortBy, String sortDir) {
        // ---- 입력 정규화 / 검증 ----
        if (term == null) term = '';
        term = term.trim();
        if (term.length() > MAX_TERM_LEN) {
            throw new AuraHandledException('Search term too long (max ' + MAX_TERM_LEN + ')');
        }
        // SOQL LIKE wildcards 안전 처리: %, _, \ 모두 escape
        String escapedTerm = escapeForLike(term);

        String safeSortField = SORT_FIELDS.get(sortBy);
        if (safeSortField == null) safeSortField = 'LastName';
        String safeSortDir = (sortDir != null && SORT_DIRS.contains(sortDir.toUpperCase()))
                                ? sortDir.toUpperCase() : 'ASC';

        // ---- SOQL 조립 (sort field/dir는 화이트리스트 통과 후만 합침) ----
        String soql =
            'SELECT Id, FirstName, LastName, Email ' +
            'FROM Contact ' +
            (term == '' ? '' : 'WHERE Name LIKE :likeTerm ') +
            'WITH USER_MODE ' +
            'ORDER BY ' + safeSortField + ' ' + safeSortDir + ' ' +
            'LIMIT ' + LIMIT_ROWS;

        Map<String, Object> binds = new Map<String, Object>{
            'likeTerm' => '%' + escapedTerm + '%'
        };

        List<Contact> rows;
        try {
            rows = (List<Contact>) Database.queryWithBinds(
                soql, binds, AccessLevel.USER_MODE);
        } catch (System.QueryException qe) {
            // FLS로 필드 접근 불가 등 — 사용자에게는 일반 메시지만
            System.debug(LoggingLevel.WARN, 'ContactSearchController.search QueryException: ' + qe.getMessage());
            return new List<ContactDTO>();
        } catch (System.NoAccessException nae) {
            throw new AuraHandledException('You do not have access to search Contacts.');
        }

        // ---- 보수적 2차 방어: stripInaccessible (FLS) ----
        SObjectAccessDecision d = Security.stripInaccessible(AccessType.READABLE, rows);
        rows = (List<Contact>) d.getRecords();

        // ---- DTO 매핑 (필드 누설 방지) ----
        List<ContactDTO> out = new List<ContactDTO>();
        for (Contact c : rows) out.add(ContactDTO.from(c));
        return out;
    }

    @TestVisible
    private static String escapeForLike(String input) {
        if (input == null || input == '') return '';
        // backslash 먼저 escape → 그 다음 % 와 _ → 마지막 single quote는 bind 변수가 처리
        return input.replace('\\','\\\\').replace('%','\\%').replace('_','\\_');
    }

    public class ContactDTO {
        @AuraEnabled public Id id;
        @AuraEnabled public String firstName;
        @AuraEnabled public String lastName;
        @AuraEnabled public String email;
        public static ContactDTO from(Contact c) {
            ContactDTO d = new ContactDTO();
            d.id        = c.Id;
            d.firstName = c.FirstName;
            d.lastName  = c.LastName;
            d.email     = c.Email;
            return d;
        }
    }
}
