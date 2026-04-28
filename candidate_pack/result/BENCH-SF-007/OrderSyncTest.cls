@isTest
private class OrderSyncTest {
    
    private class MockHttpResponseGenerator implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            System.assertEquals('POST', req.getMethod());
            System.assertEquals('callout:ERP_NC/orders', req.getEndpoint());
            
            // Idempotency-Key 검증
            System.assertNotEquals(null, req.getHeader('Idempotency-Key'));
            
            HttpResponse res = new HttpResponse();
            res.setHeader('Content-Type', 'application/json');
            res.setBody('{"status": "success"}');
            res.setStatusCode(201);
            return res;
        }
    }
    
    private class ErrorMockHttpResponseGenerator implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setBody('{"error": "Internal Server Error"}');
            res.setStatusCode(500);
            return res;
        }
    }
    
    @isTest
    static void testOrderSyncSuccess() {
        Test.setMock(HttpCalloutMock.class, new MockHttpResponseGenerator());
        
        Opportunity opp = new Opportunity(Name='Test Opp', StageName='Prospecting', CloseDate=Date.today());
        insert opp;
        
        Test.startTest();
        opp.StageName = 'Closed Won';
        update opp;
        Test.stopTest();
        
        // Queueable executed synchronously in Test.stopTest(), error logs should be 0
        System.assertEquals(0, [SELECT COUNT() FROM Error_Log__c]);
    }
    
    @isTest
    static void testOrderSyncFailureLogging() {
        Test.setMock(HttpCalloutMock.class, new ErrorMockHttpResponseGenerator());
        
        Opportunity opp = new Opportunity(Name='Test Opp 2', StageName='Prospecting', CloseDate=Date.today());
        insert opp;
        
        Test.startTest();
        System.enqueueJob(new OrderSyncQueueable(new List<Id>{opp.Id}));
        Test.stopTest();
        
        List<Error_Log__c> logs = [SELECT Id, Error_Message__c FROM Error_Log__c WHERE Opportunity__c = :opp.Id];
        System.assertEquals(1, logs.size());
        System.assert(logs[0].Error_Message__c.contains('HTTP 500'));
    }
}
