/**
 * Invocable Apex used by Flow to compute Case SLA targets.
 *
 * Bulk-safe: input list is processed in one pass, no SOQL is performed unless
 * BusinessHoursId is supplied for at least one row.
 *
 * Order-preserving: output[i] always corresponds to input[i].
 *
 * Robust: per-row errors are written to Response.warning (NOT thrown), so a
 * single bad row does not fail the whole Flow interview batch.
 */
public with sharing class CaseSlaCalculator {

    public class Request {
        @InvocableVariable(required=true label='Case Id')   public Id       caseId;
        @InvocableVariable(required=true label='Priority')  public String   priority;
        @InvocableVariable(required=true label='Created Date') public Datetime createdDate;
        @InvocableVariable(label='Business Hours Id (optional)') public Id  businessHoursId;
    }

    public class Response {
        @InvocableVariable public Id       caseId;
        @InvocableVariable public Datetime targetResponseAt;
        @InvocableVariable public Datetime targetResolutionAt;
        @InvocableVariable public String   warning;
    }

    @InvocableMethod(label='Calculate Case SLA' description='Returns target response/resolution datetimes per Case')
    public static List<Response> calculate(List<Request> requests) {
        List<Response> out = new List<Response>();
        if (requests == null || requests.isEmpty()) return out;

        // Bulk-load any referenced BusinessHours in ONE SOQL.
        Set<Id> bhIds = new Set<Id>();
        for (Request r : requests) {
            if (r != null && r.businessHoursId != null) bhIds.add(r.businessHoursId);
        }
        Map<Id, BusinessHours> bhMap = bhIds.isEmpty()
            ? new Map<Id, BusinessHours>()
            : new Map<Id, BusinessHours>([SELECT Id FROM BusinessHours WHERE Id IN :bhIds]);

        for (Request r : requests) {
            Response resp = new Response();
            try {
                if (r == null || r.caseId == null) {
                    resp.warning = 'Missing caseId.';
                } else if (r.createdDate == null) {
                    resp.caseId  = r.caseId;
                    resp.warning = 'Missing CreatedDate.';
                } else {
                    resp.caseId = r.caseId;
                    Integer respHours = priorityToHours(r.priority, true);
                    Integer resHours  = priorityToHours(r.priority, false);

                    if (r.businessHoursId == null) {
                        resp.targetResponseAt   = r.createdDate.addHours(respHours);
                        resp.targetResolutionAt = r.createdDate.addHours(resHours);
                    } else if (bhMap.containsKey(r.businessHoursId)) {
                        Long respMs = (Long) respHours * 60L * 60L * 1000L;
                        Long resMs  = (Long) resHours  * 60L * 60L * 1000L;
                        resp.targetResponseAt   =
                            BusinessHours.add(r.businessHoursId, r.createdDate, respMs);
                        resp.targetResolutionAt =
                            BusinessHours.add(r.businessHoursId, r.createdDate, resMs);
                    } else {
                        // BusinessHours Id supplied but unreadable -> degrade to wall-clock + warn.
                        resp.targetResponseAt   = r.createdDate.addHours(respHours);
                        resp.targetResolutionAt = r.createdDate.addHours(resHours);
                        resp.warning = 'BusinessHours not accessible; fell back to wall-clock.';
                    }

                    if (r.priority != null
                        && !(r.priority == 'High' || r.priority == 'Medium')
                        && r.priority != 'Low') {
                        resp.warning = (resp.warning == null ? '' : resp.warning + ' ')
                                     + 'Unknown priority "' + r.priority + '" — defaulted.';
                    }
                }
            } catch (Exception e) {
                resp.caseId  = r == null ? null : r.caseId;
                resp.warning = 'Error: ' + e.getMessage();
            }
            out.add(resp);
        }
        return out;
    }

    @TestVisible
    private static Integer priorityToHours(String priority, Boolean isResponse) {
        if (priority == 'High')   return isResponse ? 2 : 8;
        if (priority == 'Medium') return isResponse ? 4 : 24;
        return isResponse ? 8 : 48; // Low or default
    }
}
