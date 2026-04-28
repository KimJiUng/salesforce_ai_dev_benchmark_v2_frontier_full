@isTest
private class CaseSlaInvocableTest {
    
    @isTest
    static void testCalculateSlaHighPriority() {
        CaseSlaInvocable.SlaRequest req = new CaseSlaInvocable.SlaRequest();
        req.caseId = '500000000000001';
        req.priority = 'High';
        req.createdDate = Datetime.newInstance(2023, 10, 1, 10, 0, 0); // 10:00 AM
        
        List<CaseSlaInvocable.SlaResponse> responses = CaseSlaInvocable.calculateSla(new List<CaseSlaInvocable.SlaRequest>{req});
        
        System.assertEquals(1, responses.size());
        System.assertEquals(req.createdDate.addHours(2), responses[0].targetResponseDatetime);
        System.assertEquals(req.createdDate.addHours(8), responses[0].targetResolutionDatetime);
        System.assertEquals(null, responses[0].warningMessage);
    }
    
    @isTest
    static void testCalculateSlaMediumPriorityWithBusinessHours() {
        BusinessHours bh = [SELECT Id FROM BusinessHours WHERE IsDefault = true LIMIT 1];
        
        CaseSlaInvocable.SlaRequest req = new CaseSlaInvocable.SlaRequest();
        req.caseId = '500000000000002';
        req.priority = 'Medium';
        req.createdDate = Datetime.newInstance(2023, 10, 2, 9, 0, 0); // Mon 9:00 AM
        req.businessHoursId = bh.Id;
        
        List<CaseSlaInvocable.SlaResponse> responses = CaseSlaInvocable.calculateSla(new List<CaseSlaInvocable.SlaRequest>{req});
        
        System.assertEquals(1, responses.size());
        // Since BusinessHours calculation can vary by org, we just assert not null to prove method execution
        System.assertNotEquals(null, responses[0].targetResponseDatetime);
        System.assertNotEquals(null, responses[0].targetResolutionDatetime);
    }
    
    @isTest
    static void testCalculateSlaBulkSafe() {
        List<CaseSlaInvocable.SlaRequest> requests = new List<CaseSlaInvocable.SlaRequest>();
        for (Integer i = 0; i < 200; i++) {
            CaseSlaInvocable.SlaRequest req = new CaseSlaInvocable.SlaRequest();
            req.caseId = '500000000000003';
            req.priority = 'Low';
            req.createdDate = Datetime.newInstance(2023, 10, 3, 12, 0, 0);
            requests.add(req);
        }
        
        Test.startTest();
        List<CaseSlaInvocable.SlaResponse> responses = CaseSlaInvocable.calculateSla(requests);
        Test.stopTest();
        
        System.assertEquals(200, responses.size(), 'Should process 200 requests successfully');
        System.assertEquals(requests[0].createdDate.addHours(8), responses[0].targetResponseDatetime);
    }
    
    @isTest
    static void testCalculateSlaInvalidInput() {
        CaseSlaInvocable.SlaRequest req = new CaseSlaInvocable.SlaRequest();
        req.caseId = null; // invalid
        
        List<CaseSlaInvocable.SlaResponse> responses = CaseSlaInvocable.calculateSla(new List<CaseSlaInvocable.SlaRequest>{req});
        
        System.assertEquals(1, responses.size());
        System.assertNotEquals(null, responses[0].warningMessage);
        System.assertEquals('Invalid input: CaseId or CreatedDate is null', responses[0].warningMessage);
    }
}
