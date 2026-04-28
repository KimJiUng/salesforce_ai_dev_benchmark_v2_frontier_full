public class ErpClient {
    
    public static void syncOrders(List<Opportunity> opps) {
        List<Error_Log__c> errorLogs = new List<Error_Log__c>();
        
        for (Opportunity opp : opps) {
            HttpRequest req = new HttpRequest();
            req.setEndpoint('callout:ERP_NC/orders');
            req.setMethod('POST');
            req.setHeader('Content-Type', 'application/json');
            
            // 멱등성 보장을 위해 Opportunity Id를 Idempotency-Key로 헤더에 전달
            req.setHeader('Idempotency-Key', opp.Id);
            
            Map<String, Object> payload = new Map<String, Object>{
                'opportunityId' => opp.Id,
                'accountId' => opp.AccountId,
                'amount' => opp.Amount,
                'closeDate' => opp.CloseDate,
                'productSummary' => opp.Description
            };
            req.setBody(JSON.serialize(payload));
            
            Http http = new Http();
            try {
                HttpResponse res = http.send(req);
                if (res.getStatusCode() < 200 || res.getStatusCode() >= 300) {
                    errorLogs.add(createLog(opp.Id, 'HTTP ' + res.getStatusCode() + ': ' + res.getBody()));
                }
            } catch (Exception e) {
                errorLogs.add(createLog(opp.Id, 'Exception: ' + e.getMessage()));
            }
        }
        
        // 오류 발생 건만 재시도 및 추적을 위해 로깅
        if (!errorLogs.isEmpty()) {
            insert errorLogs;
        }
    }
    
    private static Error_Log__c createLog(Id oppId, String msg) {
        return new Error_Log__c(
            Opportunity__c = oppId,
            Error_Message__c = msg.left(255)
        );
    }
}
