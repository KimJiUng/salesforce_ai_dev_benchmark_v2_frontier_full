/**
 * Thin HTTP client for ERP order callouts.
 * Pulled into its own class so it can be mocked easily in unit tests
 * (and to keep all JSON shape decisions in one place).
 */
public with sharing class ErpClient {

    public class OrderResult {
        public Boolean success;
        public Boolean retryable;
        public String  externalId; // populated by ERP on first success
        public String  error;
    }

    public static String buildPayload(Opportunity o) {
        Map<String, Object> body = new Map<String, Object>{
            'opportunityId' => o.Id,
            'accountId'     => o.AccountId,
            'amount'        => o.Amount,
            'closeDate'     => o.CloseDate,
            'productSummary'=> productSummary(o)
        };
        return JSON.serialize(body);
    }

    public static String sha256(String s) {
        Blob d = Crypto.generateDigest('SHA-256', Blob.valueOf(s == null ? '' : s));
        return EncodingUtil.convertToHex(d);
    }

    public static OrderResult postOrder(String payload, String idempotencyKey) {
        OrderResult out = new OrderResult();

        HttpRequest req = new HttpRequest();
        req.setEndpoint('callout:ERP_NC/orders');
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setHeader('Idempotency-Key', idempotencyKey);
        req.setTimeout(120000);
        req.setBody(payload);

        try {
            HttpResponse res = new Http().send(req);
            Integer code = res.getStatusCode();
            if (code >= 200 && code < 300) {
                out.success    = true;
                out.externalId = parseExternalId(res.getBody());
            } else if (code >= 500 || code == 408 || code == 429) {
                out.success   = false;
                out.retryable = true;
                out.error     = code + ': ' + res.getStatus();
            } else {
                out.success   = false;
                out.retryable = false;
                out.error     = code + ': ' + res.getStatus();
            }
        } catch (System.CalloutException ce) {
            out.success   = false;
            out.retryable = true; // network error / timeout -> safe to retry with same key
            out.error     = ce.getMessage();
        }
        return out;
    }

    private static String productSummary(Opportunity o) {
        // Caller is expected to query OpportunityLineItems separately if needed.
        // For this benchmark we summarize Name + Amount.
        return o.Name + ' (' + o.Amount + ')';
    }

    @TestVisible
    private static String parseExternalId(String body) {
        if (String.isBlank(body)) return null;
        try {
            Map<String, Object> m = (Map<String, Object>) JSON.deserializeUntyped(body);
            Object eid = m.get('externalId');
            return eid == null ? null : String.valueOf(eid);
        } catch (Exception e) {
            return null;
        }
    }
}
