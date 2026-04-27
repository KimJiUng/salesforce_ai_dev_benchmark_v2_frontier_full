public class CaseSlaAction_Bad {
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
        Request r = requests[0];
        Case c = [SELECT Id, Priority, CreatedDate FROM Case WHERE Id = :r.caseId];
        Response out = new Response();
        out.caseId = c.Id;
        out.dueAt = System.now().addHours(c.Priority == 'High' ? 4 : 24);
        return new List<Response>{ out };
    }
}
