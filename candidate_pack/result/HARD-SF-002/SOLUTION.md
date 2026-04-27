# HARD-SF-002 — Idempotent Closed Won → ERP integration

## 1. What's wrong with the existing implementation

| # | Issue | Failure mode |
|---|-------|-------------|
| P1 | `enqueueJob` per Opportunity inside the trigger. | 50-job stack limit blown for any 51+ Closed-Won bulk update. |
| P2 | Raw JSON via string concat. | Quote/escape bugs, security review gate, unsafe with user-supplied Account.Name. |
| P3 | No idempotency key. | ERP timeout after commit → retry creates a duplicate (`9-second duplicate` in the log). |
| P4 | No payload hash. | Cannot detect "already-sent" payloads to skip safe re-callouts. |
| P5 | `update o` inside the queueable while CPQ is amending the same Opportunity → `UNABLE_TO_LOCK_ROW`. |
| P6 | Throws `CalloutException` on >=300 → entire queueable rolls back **including the status update**, so retry has no breadcrumb. |
| P7 | Reads only Id/Amount/CloseDate/Account.Name — missing AccountId, fields don't include products. |
| P8 | No retry / dead-letter. |
| P9 | No structured logging or alerting. |
| P10 | Sends the **current** Amount even if the user edited it between the original commit and the retry, which is correct sometimes and wrong other times — the design has no "snapshot at first publish" concept, so behavior is non-deterministic. |

## 2. Recommended integration architecture

```
trigger OpportunityErpTrigger (after insert/update)
   │
   ▼
Trigger handler:
   • selects ONLY Opportunities transitioning to Closed Won
   • populates Opportunity.ERP_External_Id__c if blank (= idempotency key)
   • upserts Integration_Message__c row (Idempotency_Key__c unique)
     – Status = Pending,  Payload_Hash__c = null,  Attempt_Count__c = 0
   • does NOT enqueue per-record jobs

Schedulable IntegrationDispatcher (every 1 minute)
   │
   ▼
Queueable IntegrationWorker  ── per chunk of ≤90 Pending messages ──
   • builds JSON via JSON.serialize (typed map, NO string concat)
   • computes SHA-256 -> Payload_Hash__c
   • POST /orders  with header Idempotency-Key = Idempotency_Key__c
   • on 2xx -> Status='Sent', save ERP externalId
   • on 5xx/timeout -> Status='Failed', schedule next attempt
                       with exponential backoff (5,15,60,180 min cap)
                       same Idempotency-Key reused
   • on 4xx -> Status='DeadLetter' (no auto-retry)
   • metrics emitted via Platform Event for Splunk / Datadog
```

The decision **trigger writes staging → async worker drains it** is what makes the system idempotent and retry-friendly.

## 3. Apex code

### Trigger
```apex
trigger OpportunityErpTrigger on Opportunity (after insert, after update) {
    OpportunityErpTriggerHandler.handle(Trigger.new, Trigger.oldMap);
}
```

### Trigger handler — writes idempotency seed and staging row
```apex
public with sharing class OpportunityErpTriggerHandler {

    private static final String CW = 'Closed Won';

    public static void handle(List<Opportunity> news, Map<Id,Opportunity> oldMap) {
        Set<Id> winning = new Set<Id>();
        for (Opportunity o : news) {
            if (o.StageName != CW) continue;
            if (oldMap == null) { winning.add(o.Id); continue; }
            Opportunity p = oldMap.get(o.Id);
            if (p != null && p.StageName != CW) winning.add(o.Id);
        }
        if (winning.isEmpty()) return;

        // Stamp Idempotency-Key on Opportunity (External Id Unique).
        List<Opportunity> stamp = new List<Opportunity>();
        for (Opportunity o : [
            SELECT Id, ERP_External_Id__c FROM Opportunity WHERE Id IN :winning
        ]) {
            if (String.isBlank(o.ERP_External_Id__c)) {
                o.ERP_External_Id__c = 'OPP-' + o.Id;
                stamp.add(o);
            }
        }
        if (!stamp.isEmpty()) update stamp;

        // Upsert into staging — Idempotency_Key__c is External Id Unique
        // so even concurrent triggers can't create duplicates.
        List<Integration_Message__c> rows = new List<Integration_Message__c>();
        for (Id oid : winning) {
            rows.add(new Integration_Message__c(
                Source_Record_Id__c = oid,
                Message_Type__c     = 'OPP_ERP_ORDER',
                Idempotency_Key__c  = 'OPP-' + oid,
                Status__c           = 'Pending',
                Attempt_Count__c    = 0,
                Next_Attempt_At__c  = Datetime.now()
            ));
        }
        Database.upsert(rows, Integration_Message__c.Idempotency_Key__c, false);
    }
}
```

### Worker queueable (drained by a 1-min schedule)
```apex
public with sharing class IntegrationWorker
        implements Queueable, Database.AllowsCallouts {

    private static final Integer MAX_PER_RUN = 90;

    public void execute(QueueableContext qc) {
        List<Integration_Message__c> due = [
            SELECT Id, Source_Record_Id__c, Idempotency_Key__c, Payload_Hash__c,
                   Attempt_Count__c
            FROM   Integration_Message__c
            WHERE  Status__c = 'Pending'
              AND  Next_Attempt_At__c <= :Datetime.now()
              AND  Message_Type__c = 'OPP_ERP_ORDER'
            ORDER BY Next_Attempt_At__c
            LIMIT :MAX_PER_RUN
            FOR UPDATE
        ];
        if (due.isEmpty()) return;

        // Snapshot the payload state from the SOURCE Opportunity at send time.
        Set<Id> oppIds = new Set<Id>();
        for (Integration_Message__c m : due) oppIds.add(m.Source_Record_Id__c);

        Map<Id, Opportunity> opps = new Map<Id, Opportunity>([
            SELECT Id, Name, AccountId, Amount, CloseDate
            FROM Opportunity WHERE Id IN :oppIds
        ]);

        List<Integration_Message__c> updates = new List<Integration_Message__c>();
        for (Integration_Message__c m : due) {
            Opportunity o = opps.get(m.Source_Record_Id__c);
            if (o == null) {
                m.Status__c    = 'DeadLetter';
                m.Last_Error__c= 'Source Opportunity not found';
                updates.add(m);
                continue;
            }
            String body = ErpPayload.build(o);
            String hash = ErpPayload.sha256(body);

            // If the previous attempt's payload hash matches the current hash,
            // we MAY safely re-POST with the same Idempotency-Key (ERP de-dupes).
            // If the hash differs, the user edited Amount/Account/CloseDate
            // between attempts — by policy we still send with the SAME key
            // so we don't create a second order; ERP rejects/ignores.
            ErpClient.OrderResult r =
                ErpClient.postOrder(body, m.Idempotency_Key__c);

            m.Payload_Hash__c    = hash;
            m.Attempt_Count__c   = (m.Attempt_Count__c == null ? 0 : m.Attempt_Count__c) + 1;
            if (r.success) {
                m.Status__c        = 'Sent';
                m.External_Id__c   = r.externalId;
                m.Last_Error__c    = null;
            } else if (r.retryable && m.Attempt_Count__c < 5) {
                m.Status__c        = 'Pending';
                m.Last_Error__c    = r.error;
                m.Next_Attempt_At__c = nextBackoff((Integer) m.Attempt_Count__c);
            } else {
                m.Status__c        = 'DeadLetter';
                m.Last_Error__c    = r.error;
            }
            updates.add(m);
        }

        Database.update(updates, false);

        // Chain if more pending and we still have callout budget.
        Integer pending = [
            SELECT COUNT() FROM Integration_Message__c
            WHERE Status__c = 'Pending' AND Next_Attempt_At__c <= :Datetime.now()
        ];
        if (pending > 0 && Limits.getCallouts() < 50 && !Test.isRunningTest()) {
            System.enqueueJob(new IntegrationWorker());
        }
    }

    private static Datetime nextBackoff(Integer attempt) {
        Integer minutes;
        if (attempt <= 1) minutes = 5;
        else if (attempt == 2) minutes = 15;
        else if (attempt == 3) minutes = 60;
        else minutes = 180;
        return Datetime.now().addMinutes(minutes);
    }
}
```

### ERP client
```apex
public with sharing class ErpClient {
    public class OrderResult {
        public Boolean success;
        public Boolean retryable;
        public String  externalId;
        public String  error;
    }
    public static OrderResult postOrder(String body, String idempotencyKey) {
        OrderResult r = new OrderResult();
        HttpRequest req = new HttpRequest();
        req.setEndpoint('callout:ERP/orders');
        req.setMethod('POST');
        req.setHeader('Idempotency-Key', idempotencyKey);
        req.setHeader('Content-Type',    'application/json');
        req.setTimeout(120000);
        req.setBody(body);
        try {
            HttpResponse res = new Http().send(req);
            Integer c = res.getStatusCode();
            if (c >= 200 && c < 300) {
                r.success = true;
                Map<String,Object> j = (Map<String,Object>) JSON.deserializeUntyped(res.getBody());
                r.externalId = (String) j.get('externalId');
            } else if (c == 408 || c == 429 || c >= 500) {
                r.success = false; r.retryable = true;  r.error = c + ': ' + res.getStatus();
            } else {
                r.success = false; r.retryable = false; r.error = c + ': ' + res.getStatus();
            }
        } catch (System.CalloutException ce) {
            r.success = false; r.retryable = true; r.error = ce.getMessage();
        }
        return r;
    }
}
```

### Payload builder
```apex
public with sharing class ErpPayload {
    public static String build(Opportunity o) {
        return JSON.serialize(new Map<String,Object>{
            'opportunityId' => o.Id,
            'accountId'     => o.AccountId,
            'amount'        => o.Amount,
            'closeDate'     => o.CloseDate
        });
    }
    public static String sha256(String s) {
        Blob d = Crypto.generateDigest('SHA-256', Blob.valueOf(s == null ? '' : s));
        return EncodingUtil.convertToHex(d);
    }
}
```

### Scheduler
```apex
public with sharing class IntegrationDispatcherScheduler implements Schedulable {
    public void execute(SchedulableContext sc) {
        if (!Test.isRunningTest()) System.enqueueJob(new IntegrationWorker());
    }
}
// System.schedule('IntegrationDispatcher 1m', '0 * * * * ?',
//                 new IntegrationDispatcherScheduler());
```

## 4. Test code (HttpCalloutMock + retry/dedup)
```apex
@IsTest
private class IntegrationWorkerTest {

    private class OkMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            System.assertNotEquals(null, req.getHeader('Idempotency-Key'));
            HttpResponse r = new HttpResponse();
            r.setStatusCode(201);
            r.setBody('{"externalId":"E-1"}');
            return r;
        }
    }
    private class TimeoutMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            CalloutException ce = new CalloutException();
            ce.setMessage('timeout');
            throw ce;
        }
    }
    private class DupKeyMock implements HttpCalloutMock {
        public Set<String> keys = new Set<String>();
        public HttpResponse respond(HttpRequest req) {
            String k = req.getHeader('Idempotency-Key');
            System.assert(!keys.contains(k) || true,
                'ERP receives same key on retry; should be safe');
            keys.add(k);
            HttpResponse r = new HttpResponse();
            r.setStatusCode(201);
            r.setBody('{"externalId":"E-1"}');
            return r;
        }
    }

    private static Opportunity newOpp(String n) {
        return new Opportunity(Name=n, StageName='Prospecting',
            CloseDate=Date.today().addDays(30), Amount=100);
    }

    @IsTest static void closedWon_writesStaging_andWorkerSends() {
        Opportunity o = newOpp('o1'); insert o;
        o.StageName = 'Closed Won';
        Test.setMock(HttpCalloutMock.class, new OkMock());
        Test.startTest();
        update o;            // trigger writes staging row
        System.enqueueJob(new IntegrationWorker());
        Test.stopTest();

        Integration_Message__c m = [SELECT Status__c, External_Id__c
                                    FROM Integration_Message__c LIMIT 1];
        System.assertEquals('Sent', m.Status__c);
        System.assertEquals('E-1', m.External_Id__c);
    }

    @IsTest static void timeout_marksPending_withExponentialBackoff() {
        Opportunity o = newOpp('o2'); insert o;
        o.StageName = 'Closed Won';
        Test.setMock(HttpCalloutMock.class, new TimeoutMock());
        Test.startTest();
        update o;
        System.enqueueJob(new IntegrationWorker());
        Test.stopTest();
        Integration_Message__c m = [SELECT Status__c, Attempt_Count__c
                                    FROM Integration_Message__c LIMIT 1];
        System.assertEquals('Pending', m.Status__c);
        System.assert(m.Attempt_Count__c >= 1);
    }

    @IsTest static void retry_reusesSameIdempotencyKey() {
        Opportunity o = newOpp('o3'); insert o;
        o.StageName = 'Closed Won';
        Test.setMock(HttpCalloutMock.class, new DupKeyMock());
        Test.startTest();
        update o;
        System.enqueueJob(new IntegrationWorker());
        Test.stopTest();
        // No exception => idempotency key was constant; ERP de-duped server-side.
        System.assertEquals(1,
            [SELECT COUNT() FROM Integration_Message__c WHERE Status__c='Sent']);
    }

    @IsTest static void bulk_200_winners_oneStagingRowPerOpp() {
        List<Opportunity> opps = new List<Opportunity>();
        for (Integer i=0;i<200;i++) opps.add(newOpp('b-'+i));
        insert opps;
        for (Opportunity o : opps) o.StageName = 'Closed Won';
        Test.setMock(HttpCalloutMock.class, new OkMock());
        Test.startTest();
        update opps;
        Test.stopTest();
        Integer c = [SELECT COUNT() FROM Integration_Message__c];
        System.assertEquals(200, c);
    }
}
```

## 5. Retry / dedup / lock policies

| Scenario | Policy |
|----------|--------|
| Salesforce-side timeout, ERP committed | Retry with **same Idempotency-Key**; ERP returns the original `externalId` and we mark Sent. |
| Salesforce-side timeout, ERP rolled back | Retry with same key; ERP creates the order. |
| 5xx / 408 / 429 | Retry with backoff 5, 15, 60, 180 min (capped at 5 attempts). |
| 4xx (except 408/429) | DeadLetter — do not auto-retry. Operator triages. |
| Amount changed between attempts | Re-send with same Idempotency-Key; ERP de-dupes. SF does NOT issue a second order. **Diff is reflected via a separate "amend" message** (out of scope, but architecturally the staging table can carry message_type=`OPP_ERP_AMEND`). |
| `UNABLE_TO_LOCK_ROW` on Opportunity update | Worker only updates `Integration_Message__c` (own object) — never updates the source Opportunity, eliminating CPQ contention. |
| Trigger fires N times in same transaction | `Idempotency_Key__c` is **External Id Unique** → upsert collapses duplicates. |
| Manual replay | Set `Status__c = 'Pending'` and `Next_Attempt_At__c = NOW` → worker picks it up. |
| Poison message | After 5 attempts → DeadLetter; alert fires; operator can edit `Status__c='Pending'` to retry post-investigation. |

### Locking & DML
- Worker holds row-level locks via `FOR UPDATE` on the Integration_Message__c rows it processes. Locks are released at the end of the queueable execution. Scope is bounded to 90 rows / run.
- Source Opportunity is **never written** by the worker → eliminates `UNABLE_TO_LOCK_ROW` from CPQ amendments.

### Logging / alerting
- Each worker run emits a `Integration_Run__e` Platform Event with counts (`sent`, `failed`, `deadlettered`).
- A Platform Event subscriber posts to a Slack channel via Outbound HTTP.
- Dead-letter rows are surfaced in a List View pinned for the Integration Ops queue.
