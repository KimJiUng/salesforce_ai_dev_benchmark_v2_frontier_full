# HARD-SF-002 - Closed Won ERP Integration Redesign

## 1. Existing code problems

- Trigger enqueues one Queueable per Opportunity; bulk 200 updates can exceed async enqueue limits.
- Queueable sends raw concatenated JSON, creating injection/formatting risk.
- Endpoint uses `callout:ERP/orders` instead of the configured Named Credential `ERP`.
- No idempotency key, so retry can create duplicate ERP orders.
- Timeout after ERP commit leaves Salesforce in Pending/Failed even though ERP may have created the order.
- Retry reads one old Opportunity snapshot by ID and can send stale Amount/Account/CloseDate without a payload policy.
- Status update on Opportunity can lock against CPQ automation.
- No durable integration log, attempt count, next retry time, or alerting.

## 2. Recommended architecture

Use an outbox:

1. Opportunity trigger detects transition to Closed Won.
2. Trigger upserts `Integration_Message__c` with:
   - `Source_Record_Id__c = Opportunity.Id`
   - `Message_Type__c = 'OpportunityOrder'`
   - `Idempotency_Key__c = Opportunity.Id + ':ERP_ORDER'`
   - `Status__c = 'Pending'`
   - `Next_Attempt_At__c = now`
3. Scheduled Queueable/Batch processes due messages in small scopes.
4. Worker locks message rows, re-queries current Opportunity, builds JSON via `JSON.serialize`, sends to `callout:ERP/orders`, and stores external ID or retry state.
5. Repeated attempts reuse the same idempotency key.

Payload policy:

- Before ERP external ID exists, retries use the latest Salesforce Opportunity values and update `Payload_Hash__c`.
- After ERP external ID exists, later changes use `PUT /orders/{externalId}` as an update flow, not another POST.

## 3. Apex skeleton

```apex
trigger OpportunityErpTrigger on Opportunity (after update) {
    Set<Id> closedWonIds = new Set<Id>();
    for (Opportunity opp : Trigger.new) {
        Opportunity oldOpp = Trigger.oldMap.get(opp.Id);
        if (opp.StageName == 'Closed Won' && oldOpp.StageName != 'Closed Won') {
            closedWonIds.add(opp.Id);
        }
    }
    OpportunityErpOutbox.stage(closedWonIds);
}
```

```apex
public with sharing class OpportunityErpOutbox {
    public static void stage(Set<Id> opportunityIds) {
        if (opportunityIds == null || opportunityIds.isEmpty()) {
            return;
        }

        List<Integration_Message__c> messages = new List<Integration_Message__c>();
        for (Id oppId : opportunityIds) {
            messages.add(new Integration_Message__c(
                Source_Record_Id__c = oppId,
                Message_Type__c = 'OpportunityOrder',
                Idempotency_Key__c = String.valueOf(oppId) + ':ERP_ORDER',
                Status__c = 'Pending',
                Attempt_Count__c = 0,
                Next_Attempt_At__c = System.now()
            ));
        }
        Database.upsert(messages, Integration_Message__c.Idempotency_Key__c, false);
    }
}
```

```apex
public with sharing class OpportunityErpMessageWorker implements Queueable, Database.AllowsCallouts {
    private final Set<Id> messageIds;

    public OpportunityErpMessageWorker(Set<Id> messageIds) {
        this.messageIds = messageIds;
    }

    public void execute(QueueableContext qc) {
        List<Integration_Message__c> messages = [
            SELECT Id, Source_Record_Id__c, Idempotency_Key__c, Attempt_Count__c, External_Id__c
            FROM Integration_Message__c
            WHERE Id IN :messageIds
            AND Status__c IN ('Pending', 'Retry')
            FOR UPDATE
        ];

        Set<Id> oppIds = new Set<Id>();
        for (Integration_Message__c msg : messages) {
            oppIds.add((Id) msg.Source_Record_Id__c);
        }

        Map<Id, Opportunity> opps = new Map<Id, Opportunity>([
            SELECT Id, AccountId, Amount, CloseDate, StageName, ERP_External_Id__c
            FROM Opportunity
            WHERE Id IN :oppIds
        ]);

        List<Integration_Message__c> messageUpdates = new List<Integration_Message__c>();
        List<Opportunity> oppUpdates = new List<Opportunity>();

        for (Integration_Message__c msg : messages) {
            Opportunity opp = opps.get((Id) msg.Source_Record_Id__c);
            if (opp == null || opp.StageName != 'Closed Won') {
                msg.Status__c = 'Cancelled';
                messageUpdates.add(msg);
                continue;
            }

            OpportunityErpClient.Response response =
                OpportunityErpClient.sendOrder(opp, msg.Idempotency_Key__c, msg.External_Id__c);

            msg.Attempt_Count__c = (msg.Attempt_Count__c == null ? 0 : msg.Attempt_Count__c) + 1;
            msg.Payload_Hash__c = response.payloadHash;

            if (response.success) {
                msg.Status__c = 'Sent';
                msg.External_Id__c = response.externalId;
                oppUpdates.add(new Opportunity(
                    Id = opp.Id,
                    ERP_Sync_Status__c = 'Sent',
                    ERP_External_Id__c = response.externalId,
                    ERP_Last_Request_Hash__c = response.payloadHash
                ));
            } else {
                msg.Status__c = 'Retry';
                msg.Last_Error__c = truncate(response.errorMessage, 255);
                msg.Next_Attempt_At__c = System.now().addMinutes(backoffMinutes(msg.Attempt_Count__c));
            }
            messageUpdates.add(msg);
        }

        Database.update(messageUpdates, false);
        Database.update(oppUpdates, false);
    }

    private static Integer backoffMinutes(Decimal attemptCount) {
        Integer attempts = attemptCount == null ? 1 : Integer.valueOf(attemptCount);
        Integer minutes = 1;
        for (Integer i = 1; i < attempts; i++) {
            minutes *= 2;
        }
        return minutes > 60 ? 60 : minutes;
    }

    private static String truncate(String value, Integer maxLength) {
        if (value == null || value.length() <= maxLength) {
            return value;
        }
        return value.substring(0, maxLength);
    }
}
```

```apex
public with sharing class OpportunityErpClient {
    public class Payload {
        public Id opportunityId;
        public Id accountId;
        public Decimal amount;
        public Date closeDate;
    }

    public class Response {
        public Boolean success;
        public String externalId;
        public String payloadHash;
        public String errorMessage;
    }

    public static Response sendOrder(Opportunity opp, String idempotencyKey, String externalId) {
        Payload payload = new Payload();
        payload.opportunityId = opp.Id;
        payload.accountId = opp.AccountId;
        payload.amount = opp.Amount;
        payload.closeDate = opp.CloseDate;

        String body = JSON.serialize(payload);
        Blob digest = Crypto.generateDigest('SHA-256', Blob.valueOf(body));

        HttpRequest req = new HttpRequest();
        req.setEndpoint(externalId == null ? 'callout:ERP/orders' : 'callout:ERP/orders/' + EncodingUtil.urlEncode(externalId, 'UTF-8'));
        req.setMethod(externalId == null ? 'POST' : 'PUT');
        req.setHeader('Content-Type', 'application/json');
        req.setHeader('Idempotency-Key', idempotencyKey);
        req.setBody(body);
        req.setTimeout(20000);

        Response out = new Response();
        out.payloadHash = EncodingUtil.convertToHex(digest);
        try {
            HttpResponse res = new Http().send(req);
            if (res.getStatusCode() >= 200 && res.getStatusCode() < 300) {
                Map<String, Object> parsed = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
                out.success = true;
                out.externalId = (String) parsed.get('externalId');
            } else {
                out.success = false;
                out.errorMessage = 'ERP status ' + res.getStatusCode() + ': ' + res.getBody();
            }
        } catch (Exception e) {
            out.success = false;
            out.errorMessage = e.getMessage();
        }
        return out;
    }
}
```

## 4. Test outline and mock

```apex
private class ErpOrderMock implements HttpCalloutMock {
    public HTTPResponse respond(HTTPRequest req) {
        System.assertEquals('callout:ERP/orders', req.getEndpoint());
        System.assertNotEquals(null, req.getHeader('Idempotency-Key'));
        System.assert(req.getBody().contains('opportunityId'));

        HttpResponse res = new HttpResponse();
        res.setStatusCode(201);
        res.setBody('{"externalId":"ERP-123"}');
        return res;
    }
}
```

Test cases:

- Closed Won transition creates one outbox row.
- Repeated trigger execution upserts the same idempotency key and does not duplicate.
- Worker sends serialized JSON with Named Credential and idempotency key.
- Timeout/500 response marks Retry and sets `Next_Attempt_At__c`.
- Retry after Amount change sends latest payload before external ID exists.
- Once external ID exists, updates go through PUT flow.

## 5. Retry, duplicate prevention, and data conflict policy

- Duplicates are prevented by `Integration_Message__c.Idempotency_Key__c` uniqueness and ERP idempotency.
- Timeout is treated as unknown outcome; retry reuses the same idempotency key.
- Payload hash records what Salesforce attempted.
- Outbox rows provide auditability and can be replayed.
- Alerts fire when attempts exceed a threshold or `Next_Attempt_At__c` is overdue.
