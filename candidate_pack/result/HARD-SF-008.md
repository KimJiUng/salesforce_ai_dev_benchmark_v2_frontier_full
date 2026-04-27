# HARD-SF-008 - Bulk Invocable Apex with Order-Preserving Output

## 1. Revised invocable Apex

```apex
public with sharing class CaseSlaAction {
    private static final Set<String> VALID_PRIORITIES = new Set<String>{ 'High', 'Medium', 'Low' };

    public class Request {
        @InvocableVariable(required=true) public Id caseId;
        @InvocableVariable public String priorityOverride;
    }

    public class Response {
        @InvocableVariable public Id caseId;
        @InvocableVariable public Datetime dueAt;
        @InvocableVariable public String error;
    }

    @InvocableMethod(label='Calculate Case SLA')
    public static List<Response> calculate(List<Request> requests) {
        List<Response> responses = initializeResponses(requests);
        if (requests == null || requests.isEmpty()) {
            return responses;
        }

        if (!Schema.sObjectType.Case.isAccessible() ||
            !Schema.sObjectType.Case.fields.Priority.getDescribe().isAccessible() ||
            !Schema.sObjectType.Case.fields.CreatedDate.getDescribe().isAccessible()) {
            for (Response res : responses) {
                res.error = 'No access to required Case fields.';
            }
            return responses;
        }

        Set<Id> caseIds = new Set<Id>();
        for (Integer i = 0; i < requests.size(); i++) {
            Request req = requests[i];
            if (req == null || req.caseId == null) {
                responses[i].error = 'caseId is required.';
                continue;
            }
            responses[i].caseId = req.caseId;

            String overridePriority = normalizePriority(req.priorityOverride);
            if (!String.isBlank(req.priorityOverride) && overridePriority == null) {
                responses[i].error = 'priorityOverride must be High, Medium, Low, or blank.';
                continue;
            }
            caseIds.add(req.caseId);
        }

        Map<Id, Case> casesById = new Map<Id, Case>();
        if (!caseIds.isEmpty()) {
            for (Case c : [
                SELECT Id, Priority, CreatedDate
                FROM Case
                WHERE Id IN :caseIds
                WITH USER_MODE
            ]) {
                casesById.put(c.Id, c);
            }
        }

        Id defaultBusinessHoursId = getDefaultBusinessHoursId();
        for (Integer i = 0; i < requests.size(); i++) {
            if (responses[i].error != null) {
                continue;
            }

            Request req = requests[i];
            Case c = casesById.get(req.caseId);
            if (c == null) {
                responses[i].error = 'Case was not found or is not accessible.';
                continue;
            }

            String priority = normalizePriority(req.priorityOverride);
            if (priority == null) {
                priority = normalizePriority(c.Priority);
            }
            Integer hours = priority == 'High' ? 4 : priority == 'Medium' ? 12 : 24;
            responses[i].dueAt = addBusinessHours(c.CreatedDate, hours, defaultBusinessHoursId);
        }

        return responses;
    }

    private static List<Response> initializeResponses(List<Request> requests) {
        List<Response> responses = new List<Response>();
        Integer size = requests == null ? 0 : requests.size();
        for (Integer i = 0; i < size; i++) {
            responses.add(new Response());
        }
        return responses;
    }

    private static String normalizePriority(String rawPriority) {
        if (String.isBlank(rawPriority)) {
            return null;
        }
        String trimmed = rawPriority.trim();
        return VALID_PRIORITIES.contains(trimmed) ? trimmed : null;
    }

    private static Datetime addBusinessHours(Datetime startAt, Integer hours, Id businessHoursId) {
        if (businessHoursId == null) {
            return startAt.addHours(hours);
        }
        Long millis = Long.valueOf(hours) * 60 * 60 * 1000;
        return BusinessHours.add(businessHoursId, startAt, millis);
    }

    private static Id getDefaultBusinessHoursId() {
        List<BusinessHours> rows = [
            SELECT Id
            FROM BusinessHours
            WHERE IsDefault = true
            LIMIT 1
        ];
        return rows.isEmpty() ? null : rows[0].Id;
    }
}
```

## 2. Test class / detailed outline

```apex
@IsTest
private class CaseSlaActionTest {
    @IsTest
    static void returnsOneResponsePerRequestInOrder() {
        Case highCase = new Case(Subject = 'High', Status = 'New', Priority = 'High', Origin = 'Phone');
        Case mediumCase = new Case(Subject = 'Medium', Status = 'New', Priority = 'Medium', Origin = 'Phone');
        insert new List<Case>{ highCase, mediumCase };

        List<CaseSlaAction.Request> requests = new List<CaseSlaAction.Request>();
        requests.add(requestFor(highCase.Id, null));
        requests.add(requestFor(mediumCase.Id, 'Low'));
        requests.add(requestFor(null, null));

        Test.startTest();
        List<CaseSlaAction.Response> responses = CaseSlaAction.calculate(requests);
        Test.stopTest();

        System.assertEquals(3, responses.size());
        System.assertEquals(highCase.Id, responses[0].caseId);
        System.assertNotEquals(null, responses[0].dueAt);
        System.assertEquals(mediumCase.Id, responses[1].caseId);
        System.assertNotEquals(null, responses[1].dueAt);
        System.assertEquals('caseId is required.', responses[2].error);
    }

    @IsTest
    static void invalidPriorityIsRowLevelError() {
        Case c = new Case(Subject = 'Invalid', Status = 'New', Priority = 'Low', Origin = 'Phone');
        insert c;

        List<CaseSlaAction.Response> responses =
            CaseSlaAction.calculate(new List<CaseSlaAction.Request>{ requestFor(c.Id, 'Urgent') });

        System.assertEquals(1, responses.size());
        System.assert(responses[0].error.contains('priorityOverride'));
    }

    @IsTest
    static void bulkTwoHundredDoesNotThrow() {
        List<Case> cases = new List<Case>();
        for (Integer i = 0; i < 200; i++) {
            cases.add(new Case(Subject = 'Bulk ' + i, Status = 'New', Priority = 'Low', Origin = 'Web'));
        }
        insert cases;

        List<CaseSlaAction.Request> requests = new List<CaseSlaAction.Request>();
        for (Case c : cases) {
            requests.add(requestFor(c.Id, 'High'));
        }

        List<CaseSlaAction.Response> responses = CaseSlaAction.calculate(requests);
        System.assertEquals(200, responses.size());
        for (CaseSlaAction.Response res : responses) {
            System.assertEquals(null, res.error);
            System.assertNotEquals(null, res.dueAt);
        }
    }

    private static CaseSlaAction.Request requestFor(Id caseId, String overridePriority) {
        CaseSlaAction.Request req = new CaseSlaAction.Request();
        req.caseId = caseId;
        req.priorityOverride = overridePriority;
        return req;
    }
}
```

Additional integration tests:

- Run as a user without Case access and assert row-level access errors.
- Pass a valid-looking but inaccessible Case Id and assert row-level not found/inaccessible error.

## 3. Flow contract and error handling

- Method returns exactly one `Response` per input request.
- Response order is the same as input order because the method preallocates responses by index.
- Missing `caseId`, invalid `priorityOverride`, inaccessible record, or absent record returns `Response.error`.
- The method performs no DML.
- `with sharing`, user-mode query, and describe checks align Apex behavior with Flow user context.
