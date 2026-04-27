# BENCH-SF-007 - Closed Won Opportunity ERP Integration

## 1. Trigger / entry point

```apex
trigger OpportunityErpOrderTrigger on Opportunity (after insert, after update) {
    OpportunityErpOrderHandler.enqueueClosedWonOrders(Trigger.new, Trigger.oldMap, Trigger.isInsert);
}
```

```apex
public with sharing class OpportunityErpOrderHandler {
    public static void enqueueClosedWonOrders(
        List<Opportunity> newRows,
        Map<Id, Opportunity> oldMap,
        Boolean isInsert
    ) {
        Set<Id> candidateIds = new Set<Id>();
        for (Opportunity opp : newRows) {
            Boolean isClosedWon = opp.StageName == 'Closed Won';
            Boolean becameClosedWon = isInsert ||
                (oldMap != null && oldMap.get(opp.Id).StageName != 'Closed Won');

            if (isClosedWon && becameClosedWon) {
                candidateIds.add(opp.Id);
            }
        }

        List<Id> ids = new List<Id>(candidateIds);
        for (Integer i = 0; i < ids.size(); i += 50) {
            Integer endIndex = i + 50;
            if (endIndex > ids.size()) {
                endIndex = ids.size();
            }
            Set<Id> chunk = new Set<Id>();
            for (Integer j = i; j < endIndex; j++) {
                chunk.add(ids[j]);
            }
            System.enqueueJob(new OpportunityErpOrderQueueable(chunk));
        }
    }
}
```

## 2. Queueable implementation

```apex
public with sharing class OpportunityErpOrderQueueable implements Queueable, Database.AllowsCallouts {
    private final Set<Id> opportunityIds;

    public OpportunityErpOrderQueueable(Set<Id> opportunityIds) {
        this.opportunityIds = opportunityIds == null ? new Set<Id>() : opportunityIds;
    }

    public void execute(QueueableContext context) {
        if (opportunityIds.isEmpty()) {
            return;
        }

        List<Opportunity> opportunities = [
            SELECT Id, AccountId, Amount, CloseDate, ERP_Sync_Status__c, ERP_External_Id__c,
                   (SELECT Quantity, UnitPrice, PricebookEntry.Product2.Name
                    FROM OpportunityLineItems)
            FROM Opportunity
            WHERE Id IN :opportunityIds
            AND StageName = 'Closed Won'
        ];

        List<Opportunity> updates = new List<Opportunity>();
        for (Opportunity opp : opportunities) {
            if (opp.ERP_Sync_Status__c == 'Sent' && opp.ERP_External_Id__c != null) {
                continue;
            }

            OpportunityErpClient.Result result = OpportunityErpClient.createOrder(opp);
            Opportunity updateRow = new Opportunity(Id = opp.Id);
            if (result.success) {
                updateRow.ERP_Sync_Status__c = 'Sent';
                updateRow.ERP_External_Id__c = result.externalId;
            } else {
                updateRow.ERP_Sync_Status__c = 'Failed';
                updateRow.ERP_Last_Error__c = truncate(result.message, 255);
            }
            updates.add(updateRow);
        }

        if (!updates.isEmpty()) {
            Database.update(updates, false);
        }
    }

    private static String truncate(String value, Integer maxLength) {
        if (value == null || value.length() <= maxLength) {
            return value;
        }
        return value.substring(0, maxLength);
    }
}
```

## 3. ERP client class

```apex
public with sharing class OpportunityErpClient {
    public class Result {
        public Boolean success;
        public String externalId;
        public String message;
    }

    public class OrderPayload {
        public Id opportunityId;
        public Id accountId;
        public Decimal amount;
        public Date closeDate;
        public List<String> productSummary = new List<String>();
    }

    public static Result createOrder(Opportunity opp) {
        OrderPayload payload = new OrderPayload();
        payload.opportunityId = opp.Id;
        payload.accountId = opp.AccountId;
        payload.amount = opp.Amount;
        payload.closeDate = opp.CloseDate;

        for (OpportunityLineItem line : opp.OpportunityLineItems) {
            payload.productSummary.add(
                line.PricebookEntry.Product2.Name + ' x ' + String.valueOf(line.Quantity)
            );
        }

        HttpRequest req = new HttpRequest();
        req.setEndpoint('callout:ERP_NC/orders');
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setHeader('Idempotency-Key', String.valueOf(opp.Id));
        req.setTimeout(20000);
        req.setBody(JSON.serialize(payload));

        Result result = new Result();
        try {
            HttpResponse res = new Http().send(req);
            if (res.getStatusCode() >= 200 && res.getStatusCode() < 300) {
                Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
                result.success = true;
                result.externalId = (String) body.get('externalId');
                result.message = 'Sent';
            } else {
                result.success = false;
                result.message = 'ERP returned ' + res.getStatusCode() + ': ' + res.getBody();
            }
        } catch (Exception e) {
            result.success = false;
            result.message = e.getMessage();
        }
        return result;
    }
}
```

## 4. Test class

```apex
@IsTest
private class OpportunityErpOrderQueueableTest {
    private class SuccessMock implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            System.assertEquals('POST', req.getMethod());
            System.assert(req.getEndpoint().contains('callout:ERP_NC/orders'));
            System.assertNotEquals(null, req.getHeader('Idempotency-Key'));
            System.assert(req.getBody().contains('opportunityId'));

            HttpResponse res = new HttpResponse();
            res.setStatusCode(201);
            res.setBody('{"externalId":"ERP-1001"}');
            return res;
        }
    }

    @IsTest
    static void sendsClosedWonOpportunity() {
        Account a = new Account(Name = 'ERP Account');
        insert a;
        Opportunity opp = new Opportunity(
            Name = 'ERP Opp',
            AccountId = a.Id,
            StageName = 'Prospecting',
            CloseDate = Date.today(),
            Amount = 100
        );
        insert opp;

        Test.setMock(HttpCalloutMock.class, new SuccessMock());
        Test.startTest();
        opp.StageName = 'Closed Won';
        update opp;
        Test.stopTest();

        Opportunity refreshed = [
            SELECT ERP_Sync_Status__c, ERP_External_Id__c
            FROM Opportunity
            WHERE Id = :opp.Id
        ];
        System.assertEquals('Sent', refreshed.ERP_Sync_Status__c);
        System.assertEquals('ERP-1001', refreshed.ERP_External_Id__c);
    }
}
```

## 5. Idempotency, retry, and error logging

- The trigger never performs a callout; it enqueues async work.
- One idempotency key per Opportunity prevents duplicate ERP orders.
- Queueable chunks avoid the 100-callout transaction limit for 200 updates.
- If ERP may commit before timing out, retry must reuse the same idempotency key.
- For production-grade retries, introduce `Integration_Message__c` as an outbox with status, attempt count, next retry time, payload hash, and last error.
