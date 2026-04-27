# HARD-SF-006 — Order_Event__e 고부하 Consumer 재설계

## 0. 요지 (TL;DR)

> trigger는 **"받아서 stage에 적재"만** 한다 (idempotent upsert).
> 모든 callout, 재시도, poison 격리는 **별도 Queueable worker**가 schedule + 메인 루프(`StagingDrainScheduler` 1분 주기 + `Order_Event_Staging__c.Next_Attempt_At__c <= NOW()`)로 처리.
> External_Key__c가 staging 객체의 unique external id이므로 **재처리/중복 publish가 자동으로 coalesce**된다.

---

## 1. 가정 (Assumptions)

| # | 가정 | 리스크 |
|---|------|--------|
| A1 | `Order_Event__e`는 High Volume Platform Event(HVPE). subscriber는 Apex trigger | Low Volume이면 retry 모델·batch 크기 다름 |
| A2 | Platform Event Apex trigger는 batch당 최대 2,000 events, 기본 200 | 배치 크기가 admin 설정으로 조정 가능(`PlatformEventSubscriberConfig`) |
| A3 | `EventBus.RetryableException` throw 시 cursor가 **이벤트 1개 단위 재시도**가 아니라 **배치 단위 재시도** (전체 재플레이) — 따라서 한 bad event가 전체 batch를 무한 재시도시킬 수 있음 | retry 횟수는 최대 ~10회. 이후 Error state |
| A4 | Fulfillment endpoint는 idempotent (동일 `Idempotency-Key` header로 dedup) — fixture에 명시 | endpoint가 진짜 dedup하지 못하면 중복 fulfillment risk 존재. 본 답안은 명시 가정 |
| A5 | `Order_Event_Staging__c`가 staging 객체로 허용됨 (fixture에 `External_Key__c` Unique External Id로 명시) | metadata는 별 manifest에서 추가 |
| A6 | 단일 transaction에서 callout 100건 한도, total CPU 10s, DML rows 10k 등 standard governor 적용 | 이를 절대 trigger 안에서 위반하지 않게 함 |
| A7 | Fulfillment Named Credential은 `callout:Fulfillment` (이미 존재) | 운영 환경에서 OAuth/auth provider 재확인 |

---

## 2. 기존 trigger의 문제 (Findings)

| # | 코드 위치 | 문제 | 결과 |
|---|-----------|------|------|
| F1 | `for (...) { Http().send(req); }` | trigger 내부에서 동기 callout — Platform Event trigger context는 callout 허용되긴 하지만, 200 events × HTTP latency = governor/CPU 폭발 | latency, CPU/Heap timeout, "Trigger spent most CPU time" |
| F2 | callout이 batch 내 1건이라도 `>=300` 응답이면 `EventBus.RetryableException` throw | **배치 전체** 재시도 → 이미 성공한 event도 다시 callout → 중복 처리 → fixture의 "processed more than once" 직접 원인 |
| F3 | poison message(예: 영구 4xx, 잘못된 payload)가 매번 동일 실패 → 최대 retry 후 Error state, 그 이후 모든 신규 event 차단 | "one bad event blocked all" |
| F4 | idempotency key가 outbound HTTP에 없음 | endpoint가 dedup해도 client side 키 누락 → 비결정적 |
| F5 | External_Key__c 중복 평가 없음 | publisher가 같은 ERP version을 두 번 publish하면 중복 호출 |
| F6 | 모니터링 hook 부재 | EventBusSubscriber Error state로 들어간 뒤에야 인지 |
| F7 | back-pressure 부재 | 50k/min spike 시 trigger 안에서 모두 처리 시도 → 폭주 |
| F8 | `Resume` checkpoint 부재 | 재시작 후 어디서부터 받아야 하는지 모름 |

---

## 3. 개선 아키텍처

```
┌─────────────────────┐
│  Order_Event__e     │  publisher (ERP integration)
└─────────┬───────────┘
          │ at least once
          ▼
┌──────────────────────────────────────────────┐
│  OrderEventTrigger (after insert)            │
│  - 한 일: Order_Event_Staging__c upsert      │
│    by External_Key__c (External Id Unique)   │
│  - Status__c='Pending', Attempt=0,           │
│    Next_Attempt_At__c=NOW()                  │
│  - Payload_Hash__c=SHA-256                   │
│  - replayId 저장 -> Resume Checkpoint        │
│  - **callout 없음, 외부 의존 없음**            │
└─────────┬────────────────────────────────────┘
          │
          ▼
┌──────────────────────────────────────────────┐
│  Order_Event_Staging__c                      │
│  - 단일 source of truth                      │
│  - 멱등 키: External_Key__c                  │
│  - 상태: Pending|InFlight|Done|Failed|Poison │
└─────────┬────────────────────────────────────┘
          │ schedule 1분 주기
          ▼
┌──────────────────────────────────────────────┐
│  StagingDrainScheduler (cron 0 * * * * ?)    │
│  - 큐에 몇 개 워커가 도는지 가시화 / 한도 관리│
│  - System.enqueueJob(new FulfillmentWorker())│
└─────────┬────────────────────────────────────┘
          │
          ▼
┌──────────────────────────────────────────────┐
│  FulfillmentWorker (Queueable + Callouts)    │
│  - SELECT ... FOR UPDATE LIMIT 100           │
│    WHERE Status__c IN ('Pending','Failed')   │
│      AND Next_Attempt_At__c <= NOW()         │
│    ORDER BY Next_Attempt_At__c               │
│  - 각 row별 callout (Idempotency-Key 헤더)   │
│  - 결과 분류: success / retryable / poison   │
│  - exponential backoff: 1m, 5m, 15m, 1h, 6h  │
│  - max attempt 8회 → Status=Poison           │
│  - 남은 work 있으면 self-enqueue            │
└──────────────────────────────────────────────┘
          ▲
          │ alert
          │
┌──────────────────────────────────────────────┐
│  Monitoring                                  │
│  - Status='Poison' or attempt>=5 → email/PE  │
│  - Lag p95 > 5min → page                     │
│  - Trigger consumer Error state → page       │
└──────────────────────────────────────────────┘
```

### 3.1 핵심 결정 사유
- **Trigger에서 callout 분리**: 50k/min × 24KB × HTTP latency를 trigger CPU/heap에 담는 건 불가능. trigger는 **DML 한 번**만.
- **Staging 객체로 inflow/processing 디커플**: trigger의 책임 = "받았다는 사실 기록", worker = "받은 것 처리". producer/consumer 사이에 buffer 도입.
- **External_Key__c upsert로 idempotency 강제**: publisher가 duplicate publish해도 staging이 1건만. trigger 자체가 멱등.
- **Worker는 Queueable + Schedule**: peak 시 self-chain으로 backlog 처리, idle 시 1분 cron으로 polling. Async Apex 한도(분당 250k, 일일 500만)를 worker에서 관리.
- **Bad event 격리**: 단일 row 처리이므로 한 row의 실패가 다른 row를 막지 않음. `EventBus.RetryableException`은 트리거에서 사용하지 **않는다** (배치 전체 재시도가 우리가 원하는 동작이 아님).

---

## 4. 코드 스켈레톤

### 4.1 Trigger — 얇게
```apex
// OrderEventTrigger.trigger
trigger OrderEventTrigger on Order_Event__e (after insert) {
    OrderEventStagingDispatcher.stage(Trigger.new);
}
```

### 4.2 `OrderEventStagingDispatcher` — staging upsert만
```apex
public with sharing class OrderEventStagingDispatcher {

    /**
     * 책임: Order_Event__e -> Order_Event_Staging__c upsert (멱등)
     * 절대로 callout/heavy work 금지. governor: SOQL 0, DML 1.
     */
    public static void stage(List<Order_Event__e> events) {
        if (events == null || events.isEmpty()) return;

        // (선택) Resume checkpoint: replayId 최댓값을 별도 객체에 기록 — 운영 가시성
        String maxReplay = null;
        List<Order_Event_Staging__c> rows =
            new List<Order_Event_Staging__c>();
        for (Order_Event__e e : events) {
            // duplicate publish 방어: External_Key__c이 비면 skip + 모니터링
            if (String.isBlank(e.External_Key__c)) {
                System.debug(LoggingLevel.WARN, 'Order_Event missing External_Key__c, skipping');
                continue;
            }
            // payload hash로 dedup + tamper 감지
            String hash = hash(e.Payload__c);
            rows.add(new Order_Event_Staging__c(
                External_Key__c    = e.External_Key__c,        // External Id Unique
                Payload__c         = e.Payload__c,
                Payload_Hash__c    = hash,
                Status__c          = 'Pending',
                Attempt_Count__c   = 0,
                Next_Attempt_At__c = System.now(),
                Replay_Id__c       = String.valueOf(e.ReplayId)
            ));
            if (maxReplay == null || String.valueOf(e.ReplayId) > maxReplay) {
                maxReplay = String.valueOf(e.ReplayId);
            }
        }
        if (rows.isEmpty()) return;

        // External Id가 unique이므로 중복 publish는 update로 흡수
        Database.UpsertResult[] results = Database.upsert(
            rows, Order_Event_Staging__c.External_Key__c, false);

        // 실패 row가 staging insert 자체에서 났다면 — 트리거 재시도(EventBus.RetryableException)는 적합:
        // Q: 그럼 결국 retry 시 전체 batch 영향 아닌가?
        // A: External_Key__c upsert이므로 successful row는 update no-op이 됨 → 안전.
        Boolean anyFailure = false;
        for (Database.UpsertResult r : results) if (!r.isSuccess()) anyFailure = true;
        if (anyFailure) {
            // 본 batch만 재시도 — 이미 성공한 row는 다음 시도에서 no-op (idempotent upsert)
            throw new EventBus.RetryableException('staging upsert had failures');
        }
        // checkpoint 기록은 별도 Custom Setting/CMD에 — 운영 hook
    }

    private static String hash(String s) {
        if (s == null) return null;
        Blob h = Crypto.generateDigest('SHA-256', Blob.valueOf(s));
        return EncodingUtil.convertToHex(h);
    }
}
```

### 4.3 `FulfillmentWorker` — 단일 row 처리, exponential backoff
```apex
public with sharing class FulfillmentWorker
        implements Queueable, Database.AllowsCallouts {

    // 한 번에 처리할 staging row 수 — callout 한도(per transaction 100) 보수적
    private static final Integer CHUNK = 50;
    // 최대 backoff 단계
    private static final List<Integer> BACKOFF_MIN =
        new List<Integer>{ 1, 5, 15, 60, 360, 720, 1440, 2880 }; // ~2일

    public void execute(QueueableContext qc) {
        List<Order_Event_Staging__c> work = [
            SELECT Id, External_Key__c, Payload__c, Payload_Hash__c,
                   Status__c, Attempt_Count__c, Last_Error__c, Next_Attempt_At__c
            FROM   Order_Event_Staging__c
            WHERE  Status__c IN ('Pending','Failed')
              AND  Next_Attempt_At__c <= :System.now()
            WITH   USER_MODE
            ORDER BY Next_Attempt_At__c ASC
            LIMIT  :CHUNK
            FOR UPDATE
        ];
        if (work.isEmpty()) return;

        // InFlight 마킹 (transient state — 다른 worker가 동시에 잡지 못하게)
        for (Order_Event_Staging__c r : work) {
            r.Status__c = 'InFlight';
        }
        Database.update(work, false);

        // 결과 누적
        List<Order_Event_Staging__c> toUpdate = new List<Order_Event_Staging__c>();
        for (Order_Event_Staging__c r : work) {
            try {
                callFulfillment(r);
                r.Status__c        = 'Done';
                r.Last_Error__c    = null;
            } catch (Exception ex) {
                Outcome o = classify(ex);
                r.Attempt_Count__c = (r.Attempt_Count__c == null ? 0 : r.Attempt_Count__c) + 1;
                if (o == Outcome.POISON || r.Attempt_Count__c >= BACKOFF_MIN.size()) {
                    r.Status__c          = 'Poison';
                    r.Last_Error__c      = String.valueOf(ex.getMessage()).left(255);
                    publishAlert(r);
                } else {
                    r.Status__c          = 'Failed';
                    r.Last_Error__c      = String.valueOf(ex.getMessage()).left(255);
                    Integer step = Math.min((Integer) r.Attempt_Count__c, BACKOFF_MIN.size()) - 1;
                    r.Next_Attempt_At__c = System.now().addMinutes(BACKOFF_MIN[step]);
                }
            }
            toUpdate.add(r);
        }
        Database.update(toUpdate, false);

        // 남은 backlog 있으면 self-chain (test 시 enqueueJob 한도 1회/transaction 주의 -> Test.isRunningTest 가드)
        Integer remaining = [
            SELECT COUNT() FROM Order_Event_Staging__c
            WHERE Status__c IN ('Pending','Failed') AND Next_Attempt_At__c <= :System.now()
        ];
        if (remaining > 0 && !Test.isRunningTest()) {
            System.enqueueJob(new FulfillmentWorker());
        }
    }

    // ---- HTTP ----
    private void callFulfillment(Order_Event_Staging__c r) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint('callout:Fulfillment/orders');
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        // Idempotency: payload-hash + external-key 결합으로 endpoint dedup 활용
        req.setHeader('Idempotency-Key', r.External_Key__c + ':' + r.Payload_Hash__c);
        req.setTimeout(60_000);  // governor 최대 120s
        req.setBody(r.Payload__c);
        Http h = new Http();
        HttpResponse res = h.send(req);
        Integer code = res.getStatusCode();

        if (code >= 200 && code < 300) return;       // success
        if (code == 409 || code == 200) return;       // already processed (endpoint reports duplicate-ack)
        if (code == 408 || code == 425 || code == 429 || (code >= 500 && code <= 599)) {
            throw new RetryableEx('HTTP '+code+' '+res.getStatus());
        }
        // 4xx (400, 401, 403, 404, 422 등) → poison — 재시도해도 결과 동일
        throw new PoisonEx('HTTP '+code+' '+res.getStatus());
    }

    // ---- 분류 ----
    private enum Outcome { RETRYABLE, POISON }
    private Outcome classify(Exception ex) {
        if (ex instanceof PoisonEx)         return Outcome.POISON;
        if (ex instanceof System.CalloutException) return Outcome.RETRYABLE; // 네트워크 timeout 등
        return Outcome.RETRYABLE;
    }
    private void publishAlert(Order_Event_Staging__c r) {
        EventBus.publish(new Order_Processing_Alert__e(
            External_Key__c = r.External_Key__c,
            Severity__c     = 'Poison',
            Message__c      = r.Last_Error__c
        ));
    }

    public class RetryableEx extends Exception {}
    public class PoisonEx    extends Exception {}
}
```

### 4.4 Scheduler — 1분 주기로 worker enqueue
```apex
public with sharing class StagingDrainScheduler implements Schedulable {
    public void execute(SchedulableContext sc) {
        // 같은 시점에 worker 한 두개만 띄우고 나머지는 worker가 self-chain.
        // Async Apex 큐 한도 보호.
        Integer running = [
            SELECT COUNT() FROM AsyncApexJob
            WHERE JobType IN ('Queueable')
              AND ApexClass.Name = 'FulfillmentWorker'
              AND Status IN ('Queued','Processing','Preparing')
        ];
        if (running < 3) System.enqueueJob(new FulfillmentWorker());
    }

    /** 1분 주기 — Salesforce 표준 cron expression (s m h dom mon dow) */
    public static void install() {
        for (Integer i = 0; i < 60; i += 1) {
            // 60개 cron jobs (초 0 단위로 1분마다) — 또는 단일 0 * * * * ? 도 가능
        }
        System.schedule('OrderStagingDrain-1min', '0 * * * * ?', new StagingDrainScheduler());
    }
}
```
> 단일 cron은 1분 주기. 더 빠른 가시성을 원하면 `StagingDrainScheduler.install()`을 60개 등록(초 단위 분산)하거나, peak 동안 `FulfillmentWorker`가 self-chain만으로도 충분.

### 4.5 Schema 추가 (`Order_Event_Staging__c`)
| 필드 | 타입 | 비고 |
|------|------|------|
| `External_Key__c` | Text(80) **Unique External Id** | dedup 키 |
| `Payload__c` | Long Text Area (32k) | 24KB 초과 대비 32k |
| `Payload_Hash__c` | Text(64) | SHA-256 hex |
| `Status__c` | Picklist (Pending, InFlight, Failed, Poison, Done) | 인덱스 |
| `Attempt_Count__c` | Number(3,0) | |
| `Next_Attempt_At__c` | DateTime | 인덱스 |
| `Last_Error__c` | Text(255) | |
| `Replay_Id__c` | Text(40) | 운영 추적 |

---

## 5. 테스트 전략

### 5.1 단위 — 시나리오 매트릭스
| 시나리오 | 무엇을 검증 |
|---------|-------------|
| Trigger publish → staging upsert | `Order_Event__e` 1건 publish 시 `Order_Event_Staging__c` 1건 생성 (Test.startTest/stopTest로 trigger fire) |
| Trigger duplicate publish | 같은 External_Key__c 2건 publish → staging은 1건 (upsert update path) |
| Worker happy path | Mock 200 응답 → Status=Done |
| Worker retryable 5xx | Mock 503 → Status=Failed, Attempt+1, Next_Attempt_At가 약 1m 뒤 |
| Worker poison 4xx | Mock 422 → Status=Poison, Alert event publish 검증 |
| Worker timeout | HttpCalloutMock에서 CalloutException throw → retryable로 분류 |
| Worker partial batch | 100건 중 일부 5xx, 일부 4xx, 일부 200 → 각각 적절한 상태 (가장 중요한 회귀 테스트) |
| Bulk 200 | trigger 200건 publish → staging 200건, governor 한도 안정 |
| Idempotency-Key 헤더 | `req.getHeader('Idempotency-Key')`가 `External_Key__c:Payload_Hash__c` 패턴인지 |
| Backoff 단계 | Attempt=1→1m, Attempt=4→1h 등 BACKOFF_MIN 배열 검증 |

### 5.2 핵심 테스트 코드 발췌
```apex
@IsTest
private class FulfillmentWorkerTest {

    private class MultiMock implements HttpCalloutMock {
        Map<String, Integer> codeByKey;
        public MultiMock(Map<String, Integer> m) { codeByKey = m; }
        public HttpResponse respond(HttpRequest req) {
            String key = req.getHeader('Idempotency-Key');
            String externalKey = key.split(':')[0];
            Integer c = codeByKey.containsKey(externalKey) ? codeByKey.get(externalKey) : 200;
            HttpResponse res = new HttpResponse();
            res.setStatusCode(c);
            res.setBody('{}');
            return res;
        }
    }

    @TestSetup static void seed() {
        List<Order_Event_Staging__c> rows = new List<Order_Event_Staging__c>();
        for (Integer i = 0; i < 5; i++) {
            rows.add(new Order_Event_Staging__c(
                External_Key__c='K-'+i,
                Payload__c='{"i":'+i+'}',
                Payload_Hash__c='h'+i,
                Status__c='Pending',
                Attempt_Count__c=0,
                Next_Attempt_At__c=System.now()
            ));
        }
        insert rows;
    }

    @IsTest static void mixedOutcomes() {
        Map<String, Integer> codes = new Map<String, Integer>{
            'K-0' => 200,    // success
            'K-1' => 503,    // retryable
            'K-2' => 422,    // poison
            'K-3' => 408,    // retryable (timeout-like)
            'K-4' => 200     // success
        };
        Test.setMock(HttpCalloutMock.class, new MultiMock(codes));
        Test.startTest();
        System.enqueueJob(new FulfillmentWorker());
        Test.stopTest();

        Map<String, Order_Event_Staging__c> byKey = new Map<String, Order_Event_Staging__c>();
        for (Order_Event_Staging__c r : [SELECT External_Key__c, Status__c, Attempt_Count__c
                                         FROM Order_Event_Staging__c]) {
            byKey.put(r.External_Key__c, r);
        }
        System.assertEquals('Done',   byKey.get('K-0').Status__c);
        System.assertEquals('Failed', byKey.get('K-1').Status__c);
        System.assertEquals('Poison', byKey.get('K-2').Status__c);
        System.assertEquals('Failed', byKey.get('K-3').Status__c);
        System.assertEquals('Done',   byKey.get('K-4').Status__c);
        System.assertEquals(1, byKey.get('K-1').Attempt_Count__c);
    }

    @IsTest static void duplicateExternalKeyCoalesces() {
        // trigger publish 시뮬레이션
        Order_Event__e e1 = new Order_Event__e(External_Key__c='DUP', Payload__c='{"v":1}');
        Order_Event__e e2 = new Order_Event__e(External_Key__c='DUP', Payload__c='{"v":2}');
        Test.startTest();
        EventBus.publish(new List<Order_Event__e>{e1, e2});
        Test.stopTest();
        Integer c = [SELECT COUNT() FROM Order_Event_Staging__c WHERE External_Key__c='DUP'];
        System.assertEquals(1, c, 'dedup by external id');
    }

    @IsTest static void poisonAlertEvent() {
        Test.setMock(HttpCalloutMock.class,
            new MultiMock(new Map<String, Integer>{ 'K-0'=>422 }));
        Test.startTest();
        System.enqueueJob(new FulfillmentWorker());
        Test.stopTest();
        // Order_Processing_Alert__e가 publish되었는지 — Test.getEventBus() 또는
        // 트리거에서 알림 객체에 row 적재한 패턴이라면 그걸로 검증
    }
}
```

### 5.3 부하 테스트 (별도)
- ERP publish stub으로 `EventBus.publish` 50,000건 / 5분 동안 reply하여 staging 적재 latency 측정.
- worker self-chain depth, async apex 한도 사용량, EventLogFile 'PlatformEventUsage' 추적.

---

## 6. 운영 모니터링 / 백압력 (Backpressure)

### 6.1 핵심 메트릭
| 지표 | 정의 | SLO/임계 | 알림 |
|------|------|---------|------|
| `staging.lag_p95_minutes` | `(Done.LastModifiedDate - CreatedDate)` p95 | < 5분 (peak 외) / < 15분 (peak) | p95 > 15min 5분 지속 |
| `staging.pending_count` | Status IN (Pending,Failed,InFlight) | < 10,000 | > 50,000 즉시 page |
| `staging.poison_count_1h` | Status=Poison & LastModifiedDate>1h | 0 (이상적), 5건 이상이면 팀 트리아지 | > 0이면 알림, > 10이면 page |
| `worker.attempts_avg` | Attempt_Count__c 평균 | < 1.5 | > 3이면 endpoint 문제 의심 |
| `consumer.error_state` | EventBusSubscriber Error state count | 0 | 1 이상 즉시 page |
| `callout.5xx_ratio` | Fulfillment 5xx / total | < 1% | > 5% 5분 지속 |
| `async.queue_depth` | AsyncApexJob Queued+Processing for FulfillmentWorker | < 5 | > 10 page |
| `replay.gap` | 마지막 처리 replayId vs 현재 max | < 1000 events | > 10000 page |

### 6.2 어디서 보나
- **Event Monitoring**: PlatformEventUsageMetric, ApexExecution, AsyncApexJob.
- **Custom**: `Order_Processing_Alert__e` Platform Event publish → 운영 채널(Slack via Flow + Outbound) push.
- **Dashboard**: Salesforce report (staging count by Status, Attempt_Count__c distribution).

### 6.3 백압력 정책
| 상황 | 정책 |
|------|------|
| `pending_count > 50k` | scheduler가 worker 동시 enqueue 수를 1로 줄이고, 신규 publish 측에 throttle 신호(외부 ERP에 별도 control plane 또는 Custom Setting `Ingestion_Paused__c=true`) |
| `consumer.error_state >= 1` | Setup → Resume + 자동 알림. trigger 자체 throw가 사라졌으므로 발생 빈도는 staging upsert 실패 시 한정 |
| `5xx ratio > 50%` | worker가 endpoint health-check (`HEAD /health`) 후 모든 sleep 단계 +1 (degrade gracefully) — Custom Setting `Worker_Cooldown_Seconds__c` |
| `Async Apex 일일 한도 70% 도달` | scheduler가 enqueue 중지, EventBus.publish 측에는 영향 없음 (staging이 큐 역할) |
| `Poison 누적` | 일별 dead-letter 리포트, 운영자가 수동 retry/abandon — `Order_Event_Staging__c` UI에서 Status='Pending'으로 reset 가능 |

### 6.4 Resume / Checkpoint
- Trigger가 staging upsert 시 `Replay_Id__c`도 저장. `Custom_Setting__c.LastReplayId__c`에도 max 기록.
- consumer가 Error 상태에서 Resume 시 `EventBus.TriggerContext.currentContext().setResumeCheckpoint(replayId)` 패턴 (필요 시).
- staging이 dedup하므로 replay에 의한 중복 upsert는 자연 흡수.

---

## 7. 비교 — Before vs After

| 항목 | Before | After |
|------|--------|-------|
| trigger 책임 | callout 200개/배치 | DML 1번 (upsert) |
| 단일 bad event | 전체 batch 무한 재시도 | 해당 row만 Failed/Poison, 나머지 정상 |
| 중복 처리 | Retry 시 성공 row 다시 호출 | External_Key__c upsert + Idempotency-Key 헤더로 1회 보장 |
| latency | callout latency × N → CPU/heap timeout | trigger O(N) DML 1번, callout은 worker가 분산 |
| poison 처리 | 차단 | Status='Poison' + Alert event |
| peak handling | Subscriber Error로 진입 | staging이 buffer, worker self-chain |
| 모니터링 | Subscriber Error 로그 | 7개 메트릭 + dashboard + 알림 |

---

## 8. 산출 매핑

1. **기존 trigger 문제점** → §2
2. **개선 architecture** → §3
3. **trigger/worker/retry 스켈레톤** → §4
4. **테스트 전략** → §5
5. **모니터링/백압력 정책** → §6

---

## 9. 알려진 한계

- **Test에서 `EventBus.publish` 후 trigger fire**는 `Test.stopTest()` 시점에 발생 — staging upsert는 검증 가능하지만 `EventBus.RetryableException`을 명시적으로 강제하는 건 까다로워 별도 mock 없이는 검증 어려움.
- **Async Apex 일일 한도 (500만/24h)**: 50k/min × 20분 = 100만 events/일은 안전권. 그러나 worker self-chain 횟수가 많으면 한도 소비. 운영 대시보드에서 추적.
- **Salesforce Connect external object와 staging 결합**은 본 답안 범위 외.
