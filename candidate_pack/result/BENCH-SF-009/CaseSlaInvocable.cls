public class CaseSlaInvocable {
    
    public class SlaRequest {
        @InvocableVariable(required=true description='Case ID')
        public Id caseId;
        
        @InvocableVariable(required=true description='Case Priority (High/Medium/Low)')
        public String priority;
        
        @InvocableVariable(required=true description='Case Created Date')
        public Datetime createdDate;
        
        @InvocableVariable(required=false description='Business Hours ID (Optional)')
        public Id businessHoursId;
    }
    
    public class SlaResponse {
        @InvocableVariable
        public Id caseId;
        
        @InvocableVariable
        public Datetime targetResponseDatetime;
        
        @InvocableVariable
        public Datetime targetResolutionDatetime;
        
        @InvocableVariable
        public String warningMessage;
    }
    
    @InvocableMethod(label='Calculate Case SLA' description='Calculates Response and Resolution targets for Case based on Priority')
    public static List<SlaResponse> calculateSla(List<SlaRequest> requests) {
        List<SlaResponse> responses = new List<SlaResponse>();
        
        for (SlaRequest req : requests) {
            SlaResponse res = new SlaResponse();
            res.caseId = req.caseId;
            
            if (req.caseId == null || req.createdDate == null) {
                res.warningMessage = 'Invalid input: CaseId or CreatedDate is null';
                responses.add(res);
                continue;
            }
            
            Integer responseHours = 8;
            Integer resolutionHours = 48;
            
            if (req.priority == 'High') {
                responseHours = 2;
                resolutionHours = 8;
            } else if (req.priority == 'Medium') {
                responseHours = 4;
                resolutionHours = 24;
            }
            
            try {
                if (req.businessHoursId != null) {
                    res.targetResponseDatetime = BusinessHours.add(req.businessHoursId, req.createdDate, responseHours * 60 * 60 * 1000L);
                    res.targetResolutionDatetime = BusinessHours.add(req.businessHoursId, req.createdDate, resolutionHours * 60 * 60 * 1000L);
                } else {
                    res.targetResponseDatetime = req.createdDate.addHours(responseHours);
                    res.targetResolutionDatetime = req.createdDate.addHours(resolutionHours);
                }
            } catch (Exception e) {
                res.warningMessage = 'SLA Calculation Error: ' + e.getMessage();
            }
            responses.add(res);
        }
        
        return responses;
    }
}
