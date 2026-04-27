# EXPERT-SF-002 - Legacy Org Stabilization 30/60/90 Plan

## 1. Incident-by-incident RCA

| Incident | Likely root cause | Impact |
|---|---|---|
| Lead assignment missed 18,000 leads | Static Boolean recursion guard stopped processing later chunks in bulk transaction; DML inside trigger loop | Lost automation for imported Leads |
| Case creation p95 9 seconds | Entitlement logic queried Contract and Asset per Case row | SOQL governor risk and user latency |
| Duplicate work orders | `@future` callout had no idempotency key, no durable log, and unsafe retries | External duplicate records |
| Partner saw internal quote attachment titles | Apex/file controller bypassed sharing/FLS or returned overbroad ContentDocument data | Security incident |
| Deployment blocked by 71% coverage | Tests rely on org data, no test factory, low coverage for changed classes | Release freeze |

## 2. Two-week hotfix plan

Day 1-2:

- Freeze risky trigger changes except SEV fixes.
- Add monitoring/logging wrapper for integration callouts and async failures.
- Patch static Boolean recursion guards to record-ID based guards.

Day 3-5:

- Bulkify Case entitlement queries with one query for Contracts and one for Assets.
- Patch Work Order integration with idempotency key and durable `Integration_Message__c` logging.
- Patch partner file Apex with `inherited sharing`, allowlists, and least-data DTO.

Day 6-8:

- Create TestDataFactory for Lead, Case, WorkOrder, Partner User, Quote/File.
- Replace top failing production-data-dependent tests.
- Add focused coverage for release-blocking classes.

Day 9-10:

- Run full regression in Full Copy.
- Deploy hotfixes behind feature flags or custom metadata switches.
- Add dashboards for duplicate-prevention, callout failures, and slow trigger timing.

## 3. 30/60/90 roadmap

30 days:

- Standardize trigger framework entry points per object.
- Replace static Boolean guards with per-record/per-operation recursion guards.
- Centralize async callout queue/outbox.
- Create test data factory and ban `SeeAllData=true`.
- Add security review checklist for all Experience Cloud Apex.

60 days:

- Move old `@future(callout=true)` jobs to Queueable/outbox workers.
- Add idempotency keys to every outbound integration.
- Build central logging object and operational dashboards.
- Refactor high-risk Case/Lead/Quote triggers into handlers.
- Introduce changed-metadata CI validation and focused test selection.

90 days:

- Consolidate unmanaged trigger frameworks.
- Add package/domain boundaries for core objects.
- Enforce PR gates: PMD/static analysis, security checks, test factory usage, coverage thresholds.
- Establish rollback/playbook for integrations and async jobs.
- Create a release governance board that allows emergency fixes without bypassing quality gates.

## 4. Code patch examples

### Snippet A - recursion guard and bulk DML

```apex
public class LeadTriggerState {
    public static Set<Id> processedIds = new Set<Id>();
}

trigger LeadTrigger on Lead (after insert, after update) {
    List<Lead> updates = new List<Lead>();
    for (Lead l : Trigger.new) {
        if (LeadTriggerState.processedIds.contains(l.Id)) {
            continue;
        }
        LeadTriggerState.processedIds.add(l.Id);
        if (l.Status != 'Assigned') {
            updates.add(new Lead(Id = l.Id, Status = 'Assigned'));
        }
    }
    if (!updates.isEmpty()) {
        update updates;
    }
}
```

### Snippet B - bulk entitlement query

```apex
Set<Id> accountIds = new Set<Id>();
for (Case c : Trigger.new) {
    if (c.AccountId != null) {
        accountIds.add(c.AccountId);
    }
}

Map<Id, Contract> contractByAccount = new Map<Id, Contract>();
for (Contract con : [
    SELECT Id, AccountId
    FROM Contract
    WHERE AccountId IN :accountIds
    AND Status = 'Activated'
]) {
    contractByAccount.put(con.AccountId, con);
}

Map<Id, Asset> assetByAccount = new Map<Id, Asset>();
for (Asset a : [
    SELECT Id, AccountId
    FROM Asset
    WHERE AccountId IN :accountIds
]) {
    assetByAccount.put(a.AccountId, a);
}
```

### Snippet C - outbox instead of future-only callout

```apex
public with sharing class WorkOrderIntegration {
    public static void stage(Set<Id> workOrderIds) {
        List<Integration_Message__c> messages = new List<Integration_Message__c>();
        for (Id workOrderId : workOrderIds) {
            messages.add(new Integration_Message__c(
                Source_Record_Id__c = workOrderId,
                Message_Type__c = 'WorkOrder',
                Idempotency_Key__c = workOrderId + ':WORK_ORDER',
                Status__c = 'Pending',
                Next_Attempt_At__c = System.now()
            ));
        }
        Database.upsert(messages, Integration_Message__c.Idempotency_Key__c, false);
    }
}
```

## 5. Release gates and operating metrics

Release gates:

- No SOQL/DML in loops.
- No new `@future` for callouts.
- All outbound integrations require idempotency key, logging, and retry policy.
- Community Apex must pass sharing/FLS review.
- Tests must create their own data.
- Coverage target: 80%+ with critical classes individually above 75%.

Metrics:

- Trigger CPU p95 by object.
- Async backlog age.
- Integration retry/poison count.
- Duplicate external IDs prevented.
- Partner security test pass rate.
- Deployment validation duration and failure rate.
