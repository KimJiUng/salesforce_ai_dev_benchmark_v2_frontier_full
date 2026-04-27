# HARD-SF-006 - Platform Event Consumer Redesign

## 1. Existing trigger problems

- Performs one synchronous HTTP callout per event inside the platform event trigger.
- A single bad payload throws and causes the whole trigger batch to retry.
- `EventBus.RetryableException` causes duplicate processing unless idempotency is implemented.
- No staging object, so events cannot be inspected, replayed, or poison-queued independently.
- No Named Credential idempotency header.
- Monitoring notices only after the subscriber reaches Error state.

## 2. Improved architecture

Trigger responsibility:

- Validate only minimal required fields.
- Upsert one `Order_Event_Staging__c` row per `External_Key__c`.
- Mark obvious poison messages without throwing.
- Use resume checkpoint only after durable staging.
- Throw `RetryableException` only for transient staging platform failures, not for bad business payloads.

Worker responsibility:

- Scheduled/Queueable worker picks due staging rows.
- Sends fulfillment callout using `callout:Fulfillment/orders`.
- Reuses `External_Key__c` as idempotency key.
- Applies retry/backoff on transient failures.
- Marks poison after max attempts or schema validation failure.

## 3. Apex trigger / worker skeleton

```apex
trigger OrderEventTrigger on Order_Event__e (after insert) {
    List<Order_Event_Staging__c> stages = new List<Order_Event_Staging__c>();

    for (Order_Event__e evt : Trigger.New) {
        Order_Event_Staging__c stage = new Order_Event_Staging__c(
            External_Key__c = evt.External_Key__c,
            Payload__c = evt.Payload__c,
            Status__c = String.isBlank(evt.External_Key__c) || String.isBlank(evt.Payload__c)
                ? 'Poison'
                : 'Pending',
            Payload_Hash__c = EncodingUtil.convertToHex(
                Crypto.generateDigest('SHA-256', Blob.valueOf(String.valueOf(evt.Payload__c)))
            ),
            Next_Attempt_At__c = System.now()
        );
        stages.add(stage);
    }

    Database.UpsertResult[] results =
        Database.upsert(stages, Order_Event_Staging__c.External_Key__c, false);

    for (Integer i = 0; i < results.size(); i++) {
        if (results[i].isSuccess()) {
            EventBus.TriggerContext.currentContext().setResumeCheckpoint(Trigger.New[i].ReplayId);
        } else {
            throw new EventBus.RetryableException(results[i].getErrors()[0].getMessage());
        }
    }
}
```

```apex
public with sharing class OrderEventStagingWorker implements Queueable, Database.AllowsCallouts {
    private final Set<Id> stagingIds;

    public OrderEventStagingWorker(Set<Id> stagingIds) {
        this.stagingIds = stagingIds;
    }

    public void execute(QueueableContext qc) {
        List<Order_Event_Staging__c> rows = [
            SELECT Id, External_Key__c, Payload__c, Attempt_Count__c
            FROM Order_Event_Staging__c
            WHERE Id IN :stagingIds
            AND Status__c IN ('Pending', 'Retry')
            FOR UPDATE
        ];

        List<Order_Event_Staging__c> updates = new List<Order_Event_Staging__c>();
        for (Order_Event_Staging__c row : rows) {
            row.Attempt_Count__c = (row.Attempt_Count__c == null ? 0 : row.Attempt_Count__c) + 1;

            if (!isValidJson(row.Payload__c)) {
                row.Status__c = 'Poison';
                row.Last_Error__c = 'Invalid JSON payload';
                updates.add(row);
                continue;
            }

            HttpRequest req = new HttpRequest();
            req.setEndpoint('callout:Fulfillment/orders');
            req.setMethod('POST');
            req.setHeader('Content-Type', 'application/json');
            req.setHeader('Idempotency-Key', row.External_Key__c);
            req.setBody(row.Payload__c);

            try {
                HttpResponse res = new Http().send(req);
                if (res.getStatusCode() >= 200 && res.getStatusCode() < 300) {
                    row.Status__c = 'Processed';
                    row.Last_Error__c = null;
                } else if (row.Attempt_Count__c >= 5) {
                    row.Status__c = 'Poison';
                    row.Last_Error__c = truncate('Fulfillment status ' + res.getStatusCode(), 255);
                } else {
                    row.Status__c = 'Retry';
                    row.Last_Error__c = truncate('Fulfillment status ' + res.getStatusCode(), 255);
                    row.Next_Attempt_At__c = System.now().addMinutes(backoffMinutes(row.Attempt_Count__c));
                }
            } catch (Exception e) {
                row.Status__c = row.Attempt_Count__c >= 5 ? 'Poison' : 'Retry';
                row.Last_Error__c = truncate(e.getMessage(), 255);
                row.Next_Attempt_At__c = System.now().addMinutes(5);
            }
            updates.add(row);
        }

        Database.update(updates, false);
    }

    private static Boolean isValidJson(String payload) {
        try {
            JSON.deserializeUntyped(payload);
            return true;
        } catch (Exception e) {
            return false;
        }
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

## 4. Test outline

- Publish valid event and assert staging row upserted with `Pending`.
- Publish duplicate `External_Key__c` and assert only one staging row exists.
- Publish missing key or invalid payload and assert `Poison`.
- Worker success sends callout with Named Credential and idempotency key, then marks `Processed`.
- Worker 500 response increments attempt and sets `Retry`.
- Max attempts marks `Poison`.

## 5. Operations and backpressure policy

- Platform Event subscriber batch size should be tuned down if staging DML contention appears.
- Worker concurrency should be capped to protect Fulfillment and Salesforce callout limits.
- Alert when p95 staging age exceeds 5 minutes.
- Alert on poison count growth or retry age over threshold.
- Dashboard: Pending, Retry, Poison, Processed per 15-minute window and oldest unprocessed event.
- Poison messages are fixed/replayed manually after payload correction.
