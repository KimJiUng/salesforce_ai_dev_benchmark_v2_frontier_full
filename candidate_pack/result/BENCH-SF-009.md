# BENCH-SF-009 - Flow Invocable Apex for Case SLA

## 1. Invocable Apex class

```apex
public with sharing class CaseSlaCalculatorAction {
    public class Request {
        @InvocableVariable(required=true) public Id caseId;
        @InvocableVariable(required=true) public String priority;
        @InvocableVariable(required=true) public Datetime createdDate;
        @InvocableVariable public Id businessHoursId;
    }

    public class Response {
        @InvocableVariable public Id caseId;
        @InvocableVariable public Datetime targetResponseAt;
        @InvocableVariable public Datetime targetResolutionAt;
        @InvocableVariable public String warningMessage;
    }

    @InvocableMethod(label='Calculate Case SLA')
    public static List<Response> calculate(List<Request> requests) {
        List<Response> responses = new List<Response>();
        if (requests == null) {
            return responses;
        }

        for (Request req : requests) {
            responses.add(calculateOne(req));
        }
        return responses;
    }

    private static Response calculateOne(Request req) {
        Response res = new Response();
        if (req == null) {
            res.warningMessage = 'Request was blank.';
            return res;
        }

        res.caseId = req.caseId;
        if (req.caseId == null) {
            res.warningMessage = 'Case Id is required.';
            return res;
        }
        if (req.createdDate == null) {
            res.warningMessage = 'CreatedDate is required.';
            return res;
        }

        Integer responseHours;
        Integer resolutionHours;
        String priority = String.isBlank(req.priority) ? 'Low' : req.priority.trim();
        if (priority == 'High') {
            responseHours = 2;
            resolutionHours = 8;
        } else if (priority == 'Medium') {
            responseHours = 4;
            resolutionHours = 24;
        } else {
            responseHours = 8;
            resolutionHours = 48;
            if (priority != 'Low') {
                res.warningMessage = 'Unknown priority used Low/default SLA.';
            }
        }

        res.targetResponseAt = addHours(req.createdDate, responseHours, req.businessHoursId);
        res.targetResolutionAt = addHours(req.createdDate, resolutionHours, req.businessHoursId);
        return res;
    }

    private static Datetime addHours(Datetime startAt, Integer hours, Id businessHoursId) {
        Long millis = Long.valueOf(hours) * 60 * 60 * 1000;
        if (businessHoursId != null) {
            return BusinessHours.add(businessHoursId, startAt, millis);
        }
        return startAt.addHours(hours);
    }
}
```

## 2. Test class

```apex
@IsTest
private class CaseSlaCalculatorActionTest {
    @IsTest
    static void calculatesHighMediumAndDefaultSla() {
        Datetime createdAt = Datetime.newInstance(2026, 1, 1, 9, 0, 0);

        List<CaseSlaCalculatorAction.Request> requests = new List<CaseSlaCalculatorAction.Request>();
        for (String priority : new List<String>{ 'High', 'Medium', 'Low' }) {
            CaseSlaCalculatorAction.Request req = new CaseSlaCalculatorAction.Request();
            req.caseId = Id.valueOf('500000000000001AAA');
            req.priority = priority;
            req.createdDate = createdAt;
            requests.add(req);
        }

        List<CaseSlaCalculatorAction.Response> responses =
            CaseSlaCalculatorAction.calculate(requests);

        System.assertEquals(3, responses.size());
        System.assertEquals(createdAt.addHours(2), responses[0].targetResponseAt);
        System.assertEquals(createdAt.addHours(8), responses[0].targetResolutionAt);
        System.assertEquals(createdAt.addHours(4), responses[1].targetResponseAt);
        System.assertEquals(createdAt.addHours(24), responses[1].targetResolutionAt);
        System.assertEquals(createdAt.addHours(8), responses[2].targetResponseAt);
        System.assertEquals(createdAt.addHours(48), responses[2].targetResolutionAt);
    }

    @IsTest
    static void preservesBulkOrderAndReportsWarnings() {
        List<CaseSlaCalculatorAction.Request> requests = new List<CaseSlaCalculatorAction.Request>();

        CaseSlaCalculatorAction.Request missingCase = new CaseSlaCalculatorAction.Request();
        missingCase.priority = 'High';
        missingCase.createdDate = System.now();
        requests.add(missingCase);

        CaseSlaCalculatorAction.Request invalidPriority = new CaseSlaCalculatorAction.Request();
        invalidPriority.caseId = Id.valueOf('500000000000002AAA');
        invalidPriority.priority = 'Urgent';
        invalidPriority.createdDate = System.now();
        requests.add(invalidPriority);

        List<CaseSlaCalculatorAction.Response> responses =
            CaseSlaCalculatorAction.calculate(requests);

        System.assertEquals(2, responses.size());
        System.assertEquals('Case Id is required.', responses[0].warningMessage);
        System.assert(responses[1].warningMessage.contains('Unknown priority'));
    }

    @IsTest
    static void usesBusinessHoursWhenProvided() {
        BusinessHours bh = [SELECT Id FROM BusinessHours WHERE IsDefault = true LIMIT 1];
        CaseSlaCalculatorAction.Request req = new CaseSlaCalculatorAction.Request();
        req.caseId = Id.valueOf('500000000000003AAA');
        req.priority = 'High';
        req.createdDate = System.now();
        req.businessHoursId = bh.Id;

        List<CaseSlaCalculatorAction.Response> responses =
            CaseSlaCalculatorAction.calculate(new List<CaseSlaCalculatorAction.Request>{ req });

        System.assertNotEquals(null, responses[0].targetResponseAt);
        System.assertNotEquals(null, responses[0].targetResolutionAt);
    }
}
```

## 3. Flow usage notes

- Flow should pass one request per Case and should not assume output order changes.
- If Business Hours are required, pass the BusinessHours Id explicitly.
- Blank or unrecognized Priority falls back to Low/default SLA and returns a warning.
- Missing `caseId` or `createdDate` returns a row-level warning instead of throwing.
- This action does not query or update Case records, so Flow controls record access for the supplied values.
