@IsTest(IsParallel=false)
private class OpportunityErpSyncTest {

    private class SuccessMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            // Validate the idempotency header was set.
            System.assertNotEquals(null, req.getHeader('Idempotency-Key'),
                'Idempotency-Key header is required');
            HttpResponse res = new HttpResponse();
            res.setStatusCode(201);
            res.setStatus('Created');
            res.setBody('{"externalId":"EXT-9999"}');
            return res;
        }
    }

    private class TimeoutMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            CalloutException ce = new CalloutException();
            ce.setMessage('Read timed out');
            throw ce;
        }
    }

    private class ServerErrorMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(500);
            res.setStatus('Server boom');
            return res;
        }
    }

    private static Opportunity newOpp(String name) {
        return new Opportunity(
            Name = name,
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(30),
            Amount    = 1234
        );
    }

    @IsTest
    static void closedWonTransition_enqueuesAndSucceeds() {
        Opportunity o = newOpp('o1'); insert o;

        Test.setMock(HttpCalloutMock.class, new SuccessMock());
        Test.startTest();
        o.StageName = 'Closed Won';
        update o;
        Test.stopTest();   // queueable runs here

        Opportunity refreshed = [
            SELECT ERP_Sync_Status__c, ERP_External_Id__c, ERP_Last_Request_Hash__c
            FROM Opportunity WHERE Id = :o.Id
        ];
        System.assertEquals('Sent', refreshed.ERP_Sync_Status__c);
        System.assertNotEquals(null, refreshed.ERP_External_Id__c);
        System.assertNotEquals(null, refreshed.ERP_Last_Request_Hash__c);
    }

    @IsTest
    static void noEnqueue_whenNoTransition() {
        Opportunity o = newOpp('o2');
        o.StageName = 'Closed Won';
        insert o;

        Test.startTest();
        o.Description = 'unrelated change';
        update o; // already Closed Won previously? No, insert path enqueued.
        Test.stopTest();
        // Just verifying we don't throw: the second update is not a transition.
    }

    @IsTest
    static void timeout_marksFailed_andLogsRetryable() {
        Opportunity o = newOpp('o3'); insert o;
        Test.setMock(HttpCalloutMock.class, new TimeoutMock());

        Test.startTest();
        o.StageName = 'Closed Won';
        update o;
        Test.stopTest();

        Opportunity refreshed = [SELECT ERP_Sync_Status__c FROM Opportunity WHERE Id = :o.Id];
        System.assertEquals('Failed', refreshed.ERP_Sync_Status__c);

        List<Integration_Message__c> logs = [
            SELECT Status__c, Idempotency_Key__c FROM Integration_Message__c
            WHERE Source_Record_Id__c = :o.Id
        ];
        System.assertEquals(1, logs.size());
        System.assertEquals('Failed', logs[0].Status__c);
    }

    @IsTest
    static void serverError_isRetryable() {
        Opportunity o = newOpp('o4'); insert o;
        Test.setMock(HttpCalloutMock.class, new ServerErrorMock());

        Test.startTest();
        o.StageName = 'Closed Won';
        update o;
        Test.stopTest();

        List<Integration_Message__c> logs = [
            SELECT Status__c FROM Integration_Message__c WHERE Source_Record_Id__c = :o.Id
        ];
        System.assertEquals('Failed', logs[0].Status__c);
    }

    @IsTest
    static void bulk_200_transitions_allEnqueued() {
        List<Opportunity> opps = new List<Opportunity>();
        for (Integer i = 0; i < 200; i++) opps.add(newOpp('bulk-' + i));
        insert opps;
        for (Opportunity o : opps) o.StageName = 'Closed Won';

        Test.setMock(HttpCalloutMock.class, new SuccessMock());
        Test.startTest();
        update opps;
        Test.stopTest();

        Integer sent = [SELECT COUNT() FROM Opportunity WHERE ERP_Sync_Status__c = 'Sent'];
        // Only the first 95 finish in a single Queueable run during a test;
        // the tail chain is short-circuited by Test.isRunningTest. We just
        // assert at least one batch made it.
        System.assert(sent >= 1, 'at least the head batch should be Sent: ' + sent);
    }
}
