/**
 * CaseSlaAction (invocable from Flow)
 *
 * 계약(Flow contract):
 *  - input N건 → output N건, 인덱스 순서 보존
 *  - row 단위 오류는 Response.error에 담는다 (전체 throw 금지)
 *  - DML 없음, sharing/CRUD/FLS 강제
 *
 * 규칙:
 *  - High = CreatedDate + 4 business hours
 *  - Medium = CreatedDate + 12 business hours
 *  - Low/default = CreatedDate + 24 business hours
 *  - priorityOverride 우선 적용 (High|Medium|Low|blank), invalid면 row error
 */
public with sharing class CaseSlaAction {

    private static final Set<String> ALLOWED =
        new Set<String>{'High','Medium','Low'};

    public class Request {
        @InvocableVariable(required=true) public Id caseId;
        @InvocableVariable               public String priorityOverride;
    }
    public class Response {
        @InvocableVariable public Id caseId;
        @InvocableVariable public Datetime dueAt;
        @InvocableVariable public String error;
    }

    @InvocableMethod(label='Calculate Case SLA' description='Returns SLA dueAt per case')
    public static List<Response> calculate(List<Request> requests) {
        // ---- 0) 결과 컨테이너를 먼저 input 크기로 미리 배치 (순서 보존) ----
        List<Response> out = new List<Response>();
        if (requests == null) return out;
        for (Integer i = 0; i < requests.size(); i++) {
            Response r = new Response();
            // caseId echo (null이어도 echo)
            if (requests[i] != null) r.caseId = requests[i].caseId;
            out.add(r);
        }
        if (requests.isEmpty()) return out;

        // ---- 1) priorityOverride 검증 (per row) ----
        // valid한 input row만 SOQL 대상에 넣기. invalid row는 error 채우고 skip.
        Map<Integer, Id> validIdxToId = new Map<Integer, Id>();
        for (Integer i = 0; i < requests.size(); i++) {
            Request req = requests[i];
            if (req == null) {
                out[i].error = 'Request is null';
                continue;
            }
            if (req.caseId == null) {
                out[i].error = 'caseId is required';
                continue;
            }
            if (req.caseId.getSObjectType() != Case.SObjectType) {
                out[i].error = 'caseId must reference a Case';
                continue;
            }
            if (req.priorityOverride != null
                    && req.priorityOverride.trim() != ''
                    && !ALLOWED.contains(req.priorityOverride)) {
                out[i].error = 'Invalid priorityOverride: ' + req.priorityOverride;
                continue;
            }
            validIdxToId.put(i, req.caseId);
        }

        // 중복 제거 후 한 번에 fetch
        Set<Id> ids = new Set<Id>(validIdxToId.values());
        if (ids.isEmpty()) return out;

        // ---- 2) Case 조회 (sharing + USER_MODE) ----
        Map<Id, Case> byId = new Map<Id, Case>();
        try {
            for (Case c : [
                SELECT Id, Priority, CreatedDate
                FROM   Case
                WHERE  Id IN :ids
                WITH   USER_MODE
            ]) {
                byId.put(c.Id, c);
            }
        } catch (System.QueryException qe) {
            // FLS로 필드 접근 불가 등 — 모든 valid row에 동일 error 마킹 후 종료
            for (Integer i : validIdxToId.keySet()) {
                out[i].error = 'Insufficient field access for Case';
            }
            return out;
        }

        // ---- 3) row별 dueAt 계산 ----
        for (Integer i : validIdxToId.keySet()) {
            Id cId = validIdxToId.get(i);
            Case c = byId.get(cId);
            if (c == null) {
                // sharing/없음/CRUD 차단 → inaccessible로 처리
                out[i].error = 'Case not found or inaccessible';
                continue;
            }
            String prio = effectivePriority(requests.get(i).priorityOverride, c.Priority);
            Integer hours = slaHours(prio);
            try {
                out[i].dueAt = BusinessHoursHelper.addBusinessHours(c.CreatedDate, hours);
            } catch (Exception ex) {
                out[i].error = 'BusinessHours error: ' + ex.getMessage();
            }
        }
        return out;
    }

    private static String effectivePriority(String override, String casePriority) {
        if (override != null && override.trim() != '' && ALLOWED.contains(override)) {
            return override;
        }
        return ALLOWED.contains(casePriority) ? casePriority : 'Low';
    }

    private static Integer slaHours(String priority) {
        if (priority == 'High')   return 4;
        if (priority == 'Medium') return 12;
        return 24; // Low / default
    }
}
