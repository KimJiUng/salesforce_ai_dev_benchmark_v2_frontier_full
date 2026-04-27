# HARD-SF-005 — Full Copy Sandbox Validation Deployment 실패 RCA & 수정 계획

## 0. 요지 (TL;DR)

5건의 실패 + 2건의 환경 차이 + coverage 부족이 동시에 발생.
근본 원인은 **단 하나가 아니라 5종류의 클래스(test isolation, env-data 의존, async timing, metadata drift, security 우회)**에 분산되어 있다.
"단기 patch로 75% 통과 → 장기적으로 파이프라인을 강화"의 2단계로 접근한다. 가장 빠른 회복 경로:
1. **단순 fix (5분 ~ 30분)**: #1 (System.runAs), #2 (test data 보강), #3 (External_Id 유니크화), #5 (Test.stopTest)
2. **환경 의존 제거 (1~2시간)**: #4 (template @TestSetup), picklist/CMD seed
3. **coverage 보강**: `RenewalOrchestrator`(+14%p), `QuotePdfController`(+33%p) 우선

---

## 1. 가정 (Assumptions)

| # | 가정 | 리스크 |
|---|------|--------|
| A1 | 모든 실패는 RunLocalTests 옵션으로 재현되며, 동일 PR로 묶인다 | 다른 PR이 끼어 있을 경우 회귀 테스트 분리 필요 |
| A2 | 'Approved Quote Template' ContentVersion은 Production에 실존하나 Full Copy Sandbox 복제 시 ContentDocumentLink/file body가 일부 누락됨 | 일부 sandbox refresh 옵션이 file 미포함 |
| A3 | `Partner_Region__c`는 Lead의 Multi-select가 아닌 단일 picklist (`APAC-Partner` 등 region 코드) | Restrict picklist면 source의 새 값이 target에 없으면 deploy fail |
| A4 | `Billing_Config__mdt.Default`의 `protected` flag mismatch는 Production에서 unprotected → source가 protected로 바꾸려는 시도 | 배포 스크립트가 metadata diff를 무시하면 Prod 권한 변동 |
| A5 | `RenewalOrchestrator`/`QuotePdfController`는 신규 클래스 → coverage threshold 적용 강제 | Production 75% threshold는 전체 평균 기준이지만 신규 deployment는 영향 큼 |

---

## 2. 실패 원인 분류표

| # | 실패 | 1차 분류 | 2차 분류 | 발생 패턴 |
|---|------|----------|----------|-----------|
| 1 | `MIXED_DML_OPERATION` (PermissionSetAssignment) | **Test Isolation / Setup-vs-NonSetup** | DML 순서 위반 | setup object(User, PermissionSetAssignment 등)와 non-setup object를 같은 transaction에서 함께 DML — `System.runAs` 없는 경우 발생 |
| 2 | `FIELD_CUSTOM_VALIDATION_EXCEPTION` (Partner_Region__c) | **Test Data Drift** | Validation rule 활성화 차이 | dev sandbox에서 validation 비활성 → test code가 필요 필드 미설정 → prod에서는 활성이라 실패 |
| 3 | `DUPLICATE_VALUE` on External_Id__c | **Test Isolation** | unique key 재사용 | 동일 transaction 내 multiple test method가 'TEST-001' 사용 — 또는 Full Copy의 기존 데이터와 충돌 |
| 4 | `List has no rows for assignment` ContentVersion | **Org Data Dependency** | Test가 org data에 의존 | template 파일을 test에서 만들지 않고 기대 — sandbox refresh 시 누락 가능 |
| 5 | `AssertException` (Expected 1000.00, Actual 0.00) | **Async Timing** | Trigger의 async rollup이 commit 전 평가 | `Test.stopTest()` 누락으로 Queueable/Future가 실행되지 않은 상태에서 assert |
| W1 | Picklist `APAC-Partner` 누락 | **Metadata Drift** | restricted picklist diff | source PR이 새 picklist value 추가 미포함 (또는 deploy 순서 오류) |
| W2 | `Billing_Config__mdt.Default` protected 차이 | **Metadata Drift / Security** | protected flag 변경 | Production은 unprotected, source는 protected — 외부 패키지 캐주얼 권한 차이 |
| C | Coverage 74%/61%/42% | **Coverage / Quality** | 신규 클래스 미달 | 부분 missing test path → release threshold 미달 |

### 2.1 분류별 일반화
- **Test Isolation**: #1 #3 — test가 org/이전 test의 상태에 의존하지 않게 설계해야 한다.
- **Test Data Drift**: #2 — validation rule, picklist, formula 등은 prod와 sandbox가 다를 수 있어 **test가 require field를 명시 set 해야 한다**.
- **Org Data Dependency**: #4 — `@TestSetup`/mock으로 격리.
- **Async Timing**: #5 — `Test.startTest`/`stopTest` boundary 강제.
- **Metadata Drift**: W1 W2 — 파이프라인이 detect/apply.
- **Security**: W2 추가 — protected metadata 변경 시 영향 평가 필요.

---

## 3. 수정 우선순위 (재검증 cycle 최소화)

> 원칙: **(a) 모두 동일 PR로 묶지 말고**, "test patch only" 한 PR + "metadata fix" 한 PR로 분리. 각각 validation deploy를 따로 돌려 실패 도메인 격리.

| 순위 | 작업 | 영향 | 소요 | PR 분리 |
|------|------|------|------|---------|
| 1 | #1 #3 #5 — test code 즉시 수정 | 5건 중 3건 즉시 통과 | 30분 | PR-A (test only) |
| 2 | #2 — test가 valid Lead 만들도록 보강 | 1건 통과 | 15분 | PR-A |
| 3 | #4 — `@TestSetup`에서 ContentVersion 생성 | 1건 통과 | 30분 | PR-A |
| 4 | W1 — picklist value `APAC-Partner` PR에 포함 | deploy warning 해소, prod에서 LeadRouting 가능 | 15분 | PR-B (metadata) |
| 5 | W2 — CMD `Default.protected` 의도 확정 후 align | metadata 일관성 | 30분 | PR-B |
| 6 | coverage — `RenewalOrchestrator`/`QuotePdfController` 단위 테스트 추가 | 75% 통과 | 4~6시간 | PR-C (tests) |
| 7 | (장기) pipeline guardrails (§5) | 재발 방지 | sprint 1~2 | PR-D |

---

## 4. 실패별 patch (코드)

### 4.1 #1 `UserProvisioningTest.createPortalUser_shouldAssignPermissionSet` — `MIXED_DML_OPERATION`

**원인**: User/PermissionSetAssignment(=setup)와 Account/Contact(=non-setup) DML을 같은 transaction에서 처리.

**Patch**:
```apex
@IsTest
static void createPortalUser_shouldAssignPermissionSet() {
    // 1) non-setup DML 먼저
    Account a = new Account(Name = 'Acme');
    insert a;
    Contact c = new Contact(LastName = 'P', AccountId = a.Id);
    insert c;

    // 2) setup DML은 System.runAs(seed user)로 분리
    User seed = new User(Id = UserInfo.getUserId());
    System.runAs(seed) {
        Profile p = [SELECT Id FROM Profile WHERE UserType = 'PowerPartner' LIMIT 1];
        User u = new User(
            Username='p+'+System.currentTimeMillis()+'@test.invalid',
            Email='p@test.invalid', Alias='pUser', LastName='Tester',
            ProfileId=p.Id, ContactId=c.Id,
            EmailEncodingKey='UTF-8', LanguageLocaleKey='en_US',
            LocaleSidKey='en_US', TimeZoneSidKey='America/Los_Angeles');
        insert u;
        PermissionSet ps = [SELECT Id FROM PermissionSet WHERE Name='Partner_Standard' LIMIT 1];
        insert new PermissionSetAssignment(AssigneeId=u.Id, PermissionSetId=ps.Id);
    }
}
```
- 핵심은 **setup DML 블록 전체를 `System.runAs` 안에 넣는 것**. `runAs`는 transaction을 분리해서 setup/non-setup 혼합을 허용.
- 또는 PermissionSet은 `@TestSetup`에서 별 transaction으로 관리.

### 4.2 #2 `LeadRoutingTest.convertLeadForPartner` — `FIELD_CUSTOM_VALIDATION_EXCEPTION`

**원인**: Validation rule이 sandbox에서 비활성, prod에서 활성. test가 `Partner_Region__c` 미설정.

**Patch**:
```apex
@IsTest
static void convertLeadForPartner() {
    Lead l = new Lead(
        FirstName='F', LastName='L',
        Company='ACME',
        LeadSource='Partner',
        Partner_Region__c='APAC-Partner'   // <-- prod validation 만족
    );
    insert l;
    // ... rest of assertions
}
```
- 추가로 **모든 test method가 같은 룰을 만족시키게 helper로 묶는다**:
```apex
@TestVisible
static Lead newPartnerLead() {
    return new Lead(FirstName='F', LastName='L', Company='ACME',
                    LeadSource='Partner', Partner_Region__c='APAC-Partner');
}
```
- W1과 함께 picklist value `APAC-Partner`를 metadata package에 포함해야 동일 로직이 prod에서 동작.

### 4.3 #3 `OpportunityRenewalBatchTest.bulkRenewal` — `DUPLICATE_VALUE`

**원인**: 모든 test method가 `External_Id__c='TEST-001'`을 사용 → Full Copy Sandbox에 이미 같은 값을 가진 row가 존재 (prod copy) 또는 같은 transaction에서 충돌.

**Patch (test data 격리 + uniqueness)**:
```apex
private static String uniqueExtId() {
    // crypto random + timestamp = collision 회피
    return 'T-' + Crypto.getRandomLong() + '-' + System.currentTimeMillis();
}
@IsTest static void bulkRenewal() {
    List<Opportunity> opps = new List<Opportunity>();
    for (Integer i = 0; i < 200; i++) {
        opps.add(new Opportunity(
            Name='R'+i, StageName='Prospecting',
            CloseDate=Date.today().addDays(30),
            External_Id__c = uniqueExtId()
        ));
    }
    insert opps;
    Test.startTest();
    Database.executeBatch(new OpportunityRenewalBatch());
    Test.stopTest();
    // assertions ...
}
```
- 진정한 격리를 원하면 `@TestSetup`에서 기존 prod 데이터에 의존하지 않도록 `WHERE External_Id__c LIKE 'T-%'` 같은 prefix scoping을 batch 진입점에도 둔다(검토 필요).

### 4.4 #4 `QuotePdfControllerTest.rendersApprovedQuote` — Template not found

**원인**: 'Approved Quote Template' ContentVersion이 sandbox에 없음 — test가 org data에 의존.

**Patch (`@TestSetup`에서 template 직접 생성)**:
```apex
@TestSetup
static void seedTemplate() {
    ContentVersion cv = new ContentVersion(
        Title = 'Approved Quote Template',
        PathOnClient = 'template.html',
        VersionData = Blob.valueOf('<html>{!Quote.Name}</html>'),
        IsMajorVersion = true,
        Origin = 'H'
    );
    insert cv;
}

@IsTest
static void rendersApprovedQuote() {
    Quote__c q = new Quote__c(Name='Q', Status__c='Approved', Total__c=100);
    insert q;
    Test.startTest();
    String html = QuotePdfController.render(q.Id);
    Test.stopTest();
    System.assert(html.contains('Q'));
}
```
- 추가로 **`QuotePdfController`도 template 못 찾았을 때 throw 대신 fallback** (404-style) 하도록 방어 코드 권장 — 운영 사고 방지.

### 4.5 #5 `AccountTriggerTest.testRollup` — async timing

**원인**: trigger가 Queueable/Future로 rollup → test가 `Test.stopTest()` 호출 전에 assert.

**Patch**:
```apex
@IsTest
static void testRollup() {
    Account a = new Account(Name='A'); insert a;
    Opportunity o = new Opportunity(
        AccountId=a.Id, Name='O', Amount=1000,
        StageName='Prospecting',
        CloseDate=Date.today().addDays(30));

    Test.startTest();
    insert o;             // trigger enqueue
    Test.stopTest();      // <-- async drain 강제

    a = [SELECT Open_Pipeline__c FROM Account WHERE Id=:a.Id];
    System.assertEquals(1000.00, a.Open_Pipeline__c);
}
```
- `Test.startTest`/`stopTest` 사이에 enqueue → `stopTest` 시점에 모든 async가 sync로 실행됨.

### 4.6 W1 Picklist `APAC-Partner`

**Patch (`Lead.Partner_Region__c` picklist value 추가)**:
```xml
<!-- force-app/main/default/objects/Lead/fields/Partner_Region__c.field-meta.xml -->
<CustomField xmlns="http://soap.sforce.com/2006/04/metadata">
    <fullName>Partner_Region__c</fullName>
    <type>Picklist</type>
    <valueSet>
        <restricted>true</restricted>
        <valueSetDefinition>
            <sorted>false</sorted>
            <value><fullName>APAC-Partner</fullName><default>false</default></value>
            <value><fullName>EMEA-Partner</fullName><default>false</default></value>
            <value><fullName>NA-Partner</fullName><default>false</default></value>
        </valueSetDefinition>
    </valueSet>
</CustomField>
```
- Restricted picklist면 **value 추가가 deployment에 포함되어야 validation 통과**. `Lead` standard value set과 record type별 `Picklist Value Set` 적용 여부도 같이 확인.

### 4.7 W2 `Billing_Config__mdt.Default` protected mismatch

**판단**:
- Production이 `protected=false`인데 source가 `protected=true`로 바꾸면 **외부 코드가 못 읽게 변동** → 외부 패키지 영향 평가 필요.
- 의도가 "외부 차단"이면 별 PR로 communicate 후 적용, 의도가 아니면 source를 `protected=false`로 align.

**Patch (의도 = 외부 비공개 유지면)**:
```xml
<!-- customMetadata/Billing_Config.Default.md-meta.xml -->
<CustomMetadata xmlns="http://soap.sforce.com/2006/04/metadata">
    <protected>true</protected>      <!-- 외부 패키지에 비노출 -->
    <values>
        ...
    </values>
</CustomMetadata>
```
- 또는 align (`protected>false`로)할 경우 release note에 명시.

---

## 5. metadata / pipeline 개선안

### 5.1 사전 검출 (PR/CI 단계)
| 위험 | 검출 방법 |
|------|-----------|
| Picklist value 누락 | CI에서 `sf project deploy validate -l RunLocalTests --target-org=ci-clone-of-prod` (=prod 동등) 강제. Prod-mirror sandbox + post-refresh script로 picklist diff |
| 누락된 validation rule | `sf project retrieve` 후 `git diff` — validation rule active flag mismatch 감지 |
| CMD protected diff | `sfdx force:source:manifest:create` + JSON diff — `.field`/`<protected>` 변화 시 PR 코멘트 자동화 |
| ContentVersion 의존 | ESLint-style rule (apex-pmd 또는 custom): test 코드가 `[SELECT ... FROM ContentVersion]`을 호출하면 fail (해당 객체는 `@TestSetup`에서만 insert) |
| External Id 충돌 | apex-pmd/Lint: test 클래스에서 `External_Id__c\s*=\s*'TEST-`처럼 hard-coded 패턴 발견 시 fail |
| Mixed DML | apex-pmd custom rule: setup-object DML과 non-setup DML이 같은 method에 있고 `System.runAs` 없으면 warning |
| Async test missing stopTest | apex-pmd: `Database.executeBatch`/`System.enqueueJob`/`@future` 호출이 있는 test method에서 `Test.startTest`/`stopTest` 없으면 fail |

### 5.2 파이프라인 단계 (제안)
```
[PR open]
  └─ static analysis (apex-pmd custom rules) — 위 6개 항목
  └─ scratch org full deploy + RunLocalTests (스코프 클래스만)
[PR ready]
  └─ Full Copy Sandbox validation deploy (RunSpecifiedTests on impacted, plus regression set)
  └─ Coverage gate: changed/new classes >= 80%
[Merge to main]
  └─ Pre-prod sandbox: deploy + smoke tests
[Prod deploy]
  └─ quick deploy (validation 결과 재사용, 24h 이내)
```

### 5.3 환경 차이 관리
- **Picklist/Record Type**: `sfdx-git-delta`로 PR 단위 retrieve 강제, value set 변경은 별 PR로 분리하여 deployment risk를 isolated.
- **Custom Metadata**: protected flag 변경은 ADR(architecture decision record) + 외부 패키지 owner sign-off.
- **ContentVersion / Email Template / Static Resource**: prod-only 자산은 sandbox refresh 시 `post-refresh-script.apex`로 seed.
- **Validation Rule active flag**: prod-mirror에서는 항상 active. dev sandbox에서 비활성화하려면 별 permission set 또는 bypass field로 운영 (validation rule이 `IsActive`를 분기하도록).

---

## 6. Coverage 개선 (단기 vs 장기)

### 6.1 단기 (75%만 통과 — 2일 안)

| 클래스 | 현재 | 목표 | 추가 테스트 |
|--------|------|------|-------------|
| `RenewalOrchestrator` | 61% | 80% | (a) Happy path 1건 (b) 빈 입력 (c) bulk 200 (d) 부분 실패 — `Database.SaveResult` mock 없이 trigger validation rule을 일부러 위반하는 row 섞기 |
| `QuotePdfController` | 42% | 80% | (a) Approved 정상 render (b) template missing fallback (c) 미인증 사용자 reject (d) bulk Quote Id |
| `PartnerUserService` | 78% | 85% (선택) | edge case 1~2개 추가 |

**예시 — `RenewalOrchestratorTest` skeleton**:
```apex
@IsTest
private class RenewalOrchestratorTest {
    @TestSetup static void seed() { /* 기본 Account/Opp */ }

    @IsTest static void happyPath() {
        Test.startTest();
        RenewalOrchestrator.run(new Set<Id>{ /* opp ids */ });
        Test.stopTest();
        // assert Renewal_Opportunity__c created
    }
    @IsTest static void emptyInput() {
        RenewalOrchestrator.run(new Set<Id>());   // no exception
    }
    @IsTest static void bulk200() {
        // insert 200 opps in setup, run, assert SOQL count <= N
    }
    @IsTest static void partialFailure() {
        // trigger validation rule 위반 row가 섞이면 failures collection 채워지는지
    }
}
```

### 6.2 장기 (60일)
- **Architecture refactor**: thin controller / fat service. `QuotePdfController`가 42%인 이유는 controller에 비즈니스 로직이 박힘 — 서비스 클래스로 추출 후 unit test ~ 90%.
- **Code coverage gate**: 신규/변경 클래스 80% 강제 (Apex Code Analyzer + Salesforce DX `--coverage-formatters json` + jest coverage gate).
- **Mutation testing** (옵션): `apex-mutation-testing-cli` 등으로 assert 누락 검출.
- **Test data factory**: `TestDataFactory.lead()`, `TestDataFactory.quote()` 등으로 validation rule 변경 시 한 곳만 수정.

---

## 7. 재검증 체크리스트 (Re-validation Cycle 최소화)

```
[ ] PR-A (test only) merged → validation deploy A: 5 failures expected to clear
[ ] PR-B (metadata: picklist + CMD protected) merged → validation deploy B: warnings clear
[ ] PR-C (coverage tests) merged → coverage >= 75% (Salesforce 기본) AND >= 80% on changed classes
[ ] Quick deploy (24h within validation) → Production
[ ] Post-deploy smoke test:
    [ ] Lead 신규 partner 'APAC-Partner' 저장 OK
    [ ] PortalUser 자동 provisioning OK
    [ ] OpportunityRenewalBatch 100건 dry run
    [ ] Quote PDF 생성 5건 (template missing fallback path 1건 포함)
    [ ] Account rollup async drain (가짜 Opp 1건 insert→3분 내 rollup 반영)
    [ ] Billing_Config__mdt.Default 외부 패키지가 읽지 못하는지 확인 (의도라면)
[ ] Rollback plan: PR-A revert (테스트만), PR-B revert (metadata), PR-C revert (테스트만) — 각각 독립 가능
```

---

## 8. 산출 매핑

1. **실패 원인 분류표** → §2
2. **수정 우선순위** → §3
3. **주요 test patch 예시** → §4 (#1~#5 + W1 W2)
4. **metadata/pipeline 개선안** → §5
5. **재검증 체크리스트** → §7
- **Coverage 단기/장기** → §6 (보너스)
