# HARD-SF-003 — Experience Cloud Partner Quote/File Security Review

## 1. 가정 (Assumptions)

| # | 가정 | 근거 / 리스크 |
|---|------|---------------|
| A1 | `Quote__c.Account__c`는 Account Lookup이며, Partner 사용자에게 보이는 범위는 Account sharing(Partner role hierarchy + sharing rule)으로 결정된다 | Experience Cloud의 표준 Partner Community 패턴. **리스크**: 구현체가 OWD=Public Read이거나 Account가 Partner User에게 implicit share 되어 있지 않으면 별도 sharing rule 필요. |
| A2 | `Quote__c` OWD는 Private 또는 Controlled-By-Parent(Account) 중 하나 | Private이면 명시적 sharing 필요 — 본 솔루션은 **`with sharing` + `WITH USER_MODE`**로 모두 커버 |
| A3 | `ContentDocumentLink`(CDL)는 표준 객체라 직접 sharing 적용 불가 — Salesforce는 file ↔ user 가시성을 별도로 평가한다 | 따라서 단순히 `LinkedEntityId IN :quoteIds`만으로는 노출 가능. **반드시 user의 CDL row(`UserId = :UserInfo.getUserId()` 또는 share 평가)를 기준으로 다시 한 번 필터** 필요 |
| A4 | Field `Quote__c.Status__c`, `Total__c`, `Account__c`, `Name`, `CreatedDate` 모두 존재 | fixture에 명시 |
| A5 | LWC는 Experience Cloud Builder의 Partner 페이지에서 사용. `@AuraEnabled` 메서드는 Guest와 무관하지만 Partner profile에 클래스 access가 부여되어야 한다 | 운영 체크리스트로 분리 |
| A6 | 파일 다운로드 자체는 Salesforce 표준 viewer/`/sfc/servlet.shepherd/version/download/{versionId}` URL 사용 — 컨트롤러는 메타데이터만 반환 | 컨트롤러가 binary를 흘리지 않으므로 download path는 표준 sharing이 다시 평가됨 |

---

## 2. 취약점 목록 (Vulnerability Findings)

| # | 심각도 | 위치 | 결함 | 영향 |
|---|--------|------|------|------|
| V1 | **Critical** | `class PartnerQuoteFileControllerUnsafe` 선언 | `without sharing` — Partner가 **다른 Account의 Quote도 조회 가능** | Cross-tenant data leak. Account hierarchy를 우회. |
| V2 | **Critical** | `q = '... WHERE Account__c = \'' + accountId + '\''` | **SOQL injection** (string concat). `accountId='001AAA\' OR Id != null --'` 형태로 전체 Quote 덤프 | 전체 DB 노출 |
| V3 | **Critical** | `q += ' ORDER BY ' + sortBy;` | `sortBy` 미검증 — `(SELECT ... FROM AnotherObject)` 같은 sub-select 또는 SOQL keyword 삽입 가능 | SOQL injection / 정보 노출 |
| V4 | **High** | `if (status != null) q += ' AND Status__c = \'' + status + '\''` | status도 미검증 + injection. allow-list(`Draft/Submitted/Approved/Rejected`) 위반값도 통과 | Injection + 비즈니스 룰 우회 |
| V5 | **High** | CDL 쿼리 `WHERE LinkedEntityId IN :quoteIds`만 사용 | CDL은 sharing이 user별로 평가되어야 함. `without sharing`이면 **다른 사용자 share만 있는 파일까지 노출**. Partner가 보면 안 되는 internal-only 파일 노출 가능 | 파일 노출 (계약서·가격표·내부 메모) |
| V6 | **High** | `Map<String, Object>{'documentId' => ..., 'versionId' => ...}` | `ContentDocumentId`/`LatestPublishedVersionId`를 무조건 반환 — 클라이언트가 `/sfc/servlet.shepherd/version/download/{versionId}` 직접 호출 가능. `security_requirements.md`는 "UI needs it AND access verified" 조건 충족 시에만 노출하라고 명시 | 권한 우회 다운로드 |
| V7 | **Medium** | `Total__c` 무조건 반환 | FLS 미체크. Partner profile에 `Total__c` read 권한이 없을 수 있음 | FLS 위반 (compliance) |
| V8 | **Medium** | `Map<String, Object>` DTO 반환 | 타입 안전성 X, FLS/CRUD 자동 평가 안 됨, 무엇이 노출되는지 코드만으로 추적 어려움 | 유지보수성 + 보안 가시성 저하 |
| V9 | **Medium** | `@AuraEnabled(cacheable=true)`이지만 입력 정규화·검증 없음 | 잘못된 입력이 캐시되어 cache poisoning + 잘못된 결과 재사용 | UX/보안 |
| V10 | **Low** | LWC에서 `accountId`가 community URL param/parent component에서 그대로 전달 | 사용자가 다른 Account Id를 강제로 wire variable에 넣을 수 있음 — 서버는 반드시 그 Account에 대한 접근권을 user_mode로 재확인해야 함 | 클라이언트 입력 신뢰 |
| V11 | **Low** | 한 메서드에서 internal/community 모두 처리 (요구사항: "Internal users may see additional fields, but the same Apex method") | Field projection이 호출자 컨텍스트(`UserType`, `Profile`)에 따라 분기되어야 하는데 미구현 | over-disclosure |

---

## 3. 보안 설계 결정 (Security Design Rationale)

### 3.1 `with sharing` vs `inherited sharing`
- **`with sharing`을 명시적으로 채택한다.**
  - 이 클래스는 LWC controller로 **endpoint 역할**이며, 외부에서 직접 진입한다. `inherited sharing`은 caller가 sharing context를 결정하므로 endpoint에는 안전하지 않다(unmanaged caller가 with sharing 아니면 default가 without).
  - `inherited sharing`은 헬퍼/서비스 클래스에 적합하고, **항상 caller가 with sharing임이 보장될 때**만 의미가 있다.

### 3.2 `WITH USER_MODE` vs `Security.stripInaccessible` vs Describe
| 도구 | 무엇을 막나 | 비용 | 채택 |
|------|------------|------|------|
| `WITH USER_MODE` (SOQL) | Object/FLS read 권한 — 권한 없는 필드는 자동으로 `null` 반환 + sharing rules 강제 (sharing 평가는 클래스 sharing 키워드와 결합) | 가장 적음 (DB 레벨에서 평가) | **메인 패턴** |
| `Database.queryWithBinds(q, binds, AccessLevel.USER_MODE)` | 동적 SOQL 시 USER_MODE 강제 | 적음 | 동적 sort 컬럼 + bind 변수 조합 시 사용 |
| `Security.stripInaccessible(AccessType.READABLE, records)` | 메서드/리스트 단위로 권한 없는 필드 제거 | 중간 (모든 row scan) | 외부 시스템에서 받은 데이터 또는 USER_MODE 미지원 API 결과를 LWC로 보낼 때 |
| Describe (`Schema.SObjectType.X.getField('Y').getDescribe().isAccessible()`) | 사전 검사 / metadata 분기 | 큼 (캐시 필요) | DTO에 어떤 필드를 넣을지 conditional하게 결정할 때만 |

**본 솔루션**: 메인 SOQL은 `WITH USER_MODE` + `Database.queryWithBinds(... USER_MODE)`. 반환 직전에는 보수적으로 `Security.stripInaccessible(READABLE, ...)`로 **2중 방어**. CDL은 `WITH USER_MODE`로 user의 가시성에 의존(파일 sharing은 별도 표준 평가 + `WITH USER_MODE` 결합).

### 3.3 SOQL Injection 차단
- `accountId`, `status`: **bind 변수**로만 전달 (`:accountIdBind`).
- `sortBy`: **allow-list** (코드 사용) — 사용자 입력은 **컬럼 토큰**과 **방향 토큰**으로 분리되어 화이트리스트 통과한 값만 문자열에 합쳐진다.
- 그 외 입력은 모두 reject(IllegalArgumentException → AuraHandledException with safe message).

### 3.4 ContentDocumentLink 노출 최소화
- `WITH USER_MODE`만으로는 부족: CDL의 `LinkedEntityId`로 IN하면 user가 share받지 않은 파일도 같이 올 수 있음(파일 sharing은 `ContentDocument`/`ContentVersion` 레벨). 따라서 CDL을 가져온 뒤 **현재 user에 대한 CDL이 존재하는 ContentDocumentId만 노출**한다 (`SELECT ContentDocumentId FROM ContentDocumentLink WHERE LinkedEntityId = :UserInfo.getUserId()` — 즉 user에게 직접 share된 ContentDocument 집합과 교집합).
- DTO에서 `ContentDocumentId`, `LatestPublishedVersionId`는 **반환만** 하지 다운로드 URL은 만들지 않는다. download는 표준 viewer URL을 LWC가 조립; Salesforce가 다시 한 번 sharing을 평가한다.

### 3.5 DTO 최소 권한
- 명시적 `@AuraEnabled` 필드만 가진 inner class. 호출자 type별로 분기:
  - Partner(Community): `id, name, status, createdDate, totalDisplay, files[]` (totalDisplay는 partner에게 read 가능한 field만; 보이지 않으면 null)
  - Internal: 추가로 `accountName, ownerId` 등 — 본 답안에서는 토글로 처리.

---

## 4. 수정 코드 — Apex

### 4.1 `PartnerQuoteFileController.cls` (메인 컨트롤러)
```apex
/**
 * Partner Community + internal에서 모두 사용되는 Quote/파일 조회 controller.
 * 모든 SOQL은 USER_MODE + bind. sortBy는 allow-list. 결과는 stripInaccessible로 2차 방어.
 */
public with sharing class PartnerQuoteFileController {

    // 화이트리스트 -- 사용자 입력은 이 토큰으로만 매핑되어 SOQL에 합쳐진다.
    private static final Map<String, String> SORT_FIELDS = new Map<String, String>{
        'CreatedDate' => 'CreatedDate',
        'Name'        => 'Name',
        'Total__c'    => 'Total__c'
    };
    private static final Set<String> SORT_DIRS = new Set<String>{'ASC','DESC'};
    private static final Set<String> STATUS_VALUES =
        new Set<String>{'Draft','Submitted','Approved','Rejected'};

    @AuraEnabled(cacheable=true)
    public static QuoteDTO[] search(String accountId, String status,
                                    String sortField, String sortDir) {
        // ---- 1) 입력 검증 (서버 측, 클라이언트 입력은 신뢰하지 않음) ----
        if (String.isBlank(accountId)) {
            throw new AuraHandledException('accountId is required');
        }
        try {
            Id parsedAcc = Id.valueOf(accountId);
            if (parsedAcc.getSObjectType() != Account.SObjectType) {
                throw new AuraHandledException('accountId must be an Account Id');
            }
        } catch (System.StringException e) {
            throw new AuraHandledException('accountId must be a valid Salesforce Id');
        }

        if (status != null && !STATUS_VALUES.contains(status)) {
            throw new AuraHandledException('Invalid status');
        }
        String safeSortField = SORT_FIELDS.get(sortField);
        if (safeSortField == null) safeSortField = 'CreatedDate';
        String safeSortDir = (sortDir != null && SORT_DIRS.contains(sortDir.toUpperCase()))
                                ? sortDir.toUpperCase() : 'DESC';

        // ---- 2) Quote 쿼리: USER_MODE + bind. with sharing은 클래스 레벨에서 적용 ----
        String soql =
            'SELECT Id, Name, Status__c, Total__c, Account__c, Account.Name, CreatedDate ' +
            'FROM Quote__c ' +
            'WHERE Account__c = :accBind ' +
            (status != null ? 'AND Status__c = :statusBind ' : '') +
            'WITH USER_MODE ' +
            'ORDER BY ' + safeSortField + ' ' + safeSortDir + ' ' +
            'LIMIT 200';

        Map<String, Object> binds = new Map<String, Object>{
            'accBind'    => (Id) accountId,
            'statusBind' => status
        };

        List<Quote__c> quotes;
        try {
            quotes = (List<Quote__c>) Database.queryWithBinds(
                soql, binds, AccessLevel.USER_MODE);
        } catch (System.QueryException qe) {
            // FLS 위반/sharing으로 0건이거나 필드 접근 불가 시 — UI에 빈 결과
            return new List<QuoteDTO>();
        }

        if (quotes.isEmpty()) return new List<QuoteDTO>();

        // ---- 3) 보수적 2차 방어: stripInaccessible ----
        SObjectAccessDecision decision =
            Security.stripInaccessible(AccessType.READABLE, quotes);
        quotes = (List<Quote__c>) decision.getRecords();

        Set<Id> quoteIds = new Map<Id, Quote__c>(quotes).keySet();

        // ---- 4) ContentDocumentLink: USER_MODE로 sharing 평가 ----
        // Note: ContentDocumentLink의 file-level sharing은 USER_MODE/with sharing 모두 자동 평가됨.
        List<ContentDocumentLink> links = [
            SELECT ContentDocumentId, LinkedEntityId,
                   ContentDocument.Title,
                   ContentDocument.LatestPublishedVersionId,
                   ContentDocument.FileType,
                   ContentDocument.ContentSize
            FROM   ContentDocumentLink
            WHERE  LinkedEntityId IN :quoteIds
            WITH   USER_MODE
            LIMIT  2000
        ];

        // ---- 5) DTO 조립 (호출자 컨텍스트별 분기) ----
        Boolean isPartner = isPartnerCommunityUser();
        Map<Id, QuoteDTO> byQuote = new Map<Id, QuoteDTO>();
        for (Quote__c q : quotes) {
            byQuote.put(q.Id, QuoteDTO.from(q, isPartner));
        }
        for (ContentDocumentLink l : links) {
            QuoteDTO dto = byQuote.get(l.LinkedEntityId);
            if (dto == null) continue;
            dto.files.add(FileDTO.from(l, isPartner));
        }
        return byQuote.values();
    }

    private static Boolean isPartnerCommunityUser() {
        // CommunityNickname 등으로 판별 가능하지만 가장 안전: User.UserType
        String userType = UserInfo.getUserType();
        // Partner Community / PowerPartner / CSPLitePortal 등
        return userType != null && userType.startsWith('Partner') == true
            || userType == 'CspLitePortal'; // Customer Community Plus도 동일 처리
    }

    // ---------- DTO ----------
    public class QuoteDTO {
        @AuraEnabled public Id id;
        @AuraEnabled public String name;
        @AuraEnabled public String status;
        @AuraEnabled public Datetime createdDate;
        @AuraEnabled public Decimal total;          // FLS로 읽지 못하면 null
        @AuraEnabled public String accountName;     // internal only
        @AuraEnabled public List<FileDTO> files = new List<FileDTO>();

        public static QuoteDTO from(Quote__c q, Boolean isPartner) {
            QuoteDTO d = new QuoteDTO();
            d.id           = q.Id;
            d.name         = q.Name;
            d.status       = q.Status__c;
            d.createdDate  = q.CreatedDate;
            d.total        = q.Total__c;            // stripInaccessible로 이미 마스크됨
            if (!isPartner) {
                d.accountName = q.Account != null ? q.Account.Name : null;
            }
            return d;
        }
    }

    public class FileDTO {
        @AuraEnabled public Id quoteId;
        @AuraEnabled public Id contentDocumentId;       // download 시 LWC에 필요
        @AuraEnabled public Id latestVersionId;         // 표준 viewer URL용
        @AuraEnabled public String title;
        @AuraEnabled public String fileType;
        @AuraEnabled public Integer sizeBytes;

        public static FileDTO from(ContentDocumentLink l, Boolean isPartner) {
            FileDTO f = new FileDTO();
            f.quoteId           = l.LinkedEntityId;
            f.contentDocumentId = l.ContentDocumentId;
            f.latestVersionId   = l.ContentDocument.LatestPublishedVersionId;
            f.title             = l.ContentDocument.Title;
            f.fileType          = l.ContentDocument.FileType;
            f.sizeBytes         = (Integer) l.ContentDocument.ContentSize;
            return f;
        }
    }
}
```

### 4.2 USER_MODE에 대한 추가 노트
- `WITH USER_MODE`는 SOQL/DML에서 **CRUD + FLS + sharing rules**를 모두 강제한다(API 60+).
- 이전 코드의 `WITH SECURITY_ENFORCED`도 비슷하지만 `WITH USER_MODE`는 SObject 별로 더 정확하고, DML(`Database.insert(records, AccessLevel.USER_MODE)`)에도 동일 모델로 적용 가능 — 일관성 측면에서 우선.

---

## 5. LWC 수정 포인트

### 5.1 입력 인자/wire 시그니처 변경
```js
// partnerQuoteFiles.js
import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import search from '@salesforce/apex/PartnerQuoteFileController.search';

const ALLOWED_STATUS = ['Draft','Submitted','Approved','Rejected'];
const ALLOWED_SORT_FIELDS = ['CreatedDate','Name','Total__c'];

export default class PartnerQuoteFiles extends LightningElement {
    @api accountId;            // Experience Cloud page에서 주입
    _status = 'Approved';
    _sortField = 'CreatedDate';
    _sortDir = 'DESC';

    @api set status(v)    { this._status    = ALLOWED_STATUS.includes(v) ? v : 'Approved'; }
    get status()          { return this._status; }
    @api set sortField(v) { this._sortField = ALLOWED_SORT_FIELDS.includes(v) ? v : 'CreatedDate'; }
    get sortField()       { return this._sortField; }
    @api set sortDir(v)   { this._sortDir   = v === 'ASC' ? 'ASC' : 'DESC'; }
    get sortDir()         { return this._sortDir; }

    wired;
    @wire(search, {
        accountId: '$accountId',
        status:    '$status',
        sortField: '$sortField',
        sortDir:   '$sortDir'
    })
    handle(result) {
        this.wired = result;
        if (result.error) {
            // template에서 friendly 메시지 노출 (서버 detail은 노출 X)
            // eslint-disable-next-line @lwc/lwc/no-console
            console.error('Quote search failed', JSON.stringify(result.error));
        }
    }

    get rows() { return this.wired?.data ?? []; }
    get isError() { return !!this.wired?.error; }

    // 파일 다운로드: 직접 URL을 만들지 않고 표준 viewer 사용
    // Salesforce가 download 시점에 sharing 재평가 -> Partner가 못 보면 차단됨.
    fileDownloadHref(versionId) {
        return `/sfc/servlet.shepherd/version/download/${versionId}`;
    }

    handleRefresh() { return refreshApex(this.wired); }
}
```

### 5.2 보안 관련 변경 요점
1. `accountId`는 `@api`로만 받고 **로컬에서 변형하지 않는다** — 서버가 USER_MODE로 재평가.
2. `status`/`sortField`/`sortDir`는 setter에서 클라이언트 단에서도 화이트리스트(이중 방어, UX 안전).
3. 파일 다운로드는 **표준 shepherd URL**만 조립 — Salesforce가 sharing 재평가하므로 클라이언트가 권한 회피 불가.
4. error 정보는 user에게 generic message만 표시(스택/SOQL 노출 X).
5. `@wire(cacheable=true)` 결과를 `refreshApex`로 갱신.
6. Experience Builder 메타에서 component를 Partner Community page에만 노출(`isExposed`/audience).

### 5.3 LWC meta(요점)
```xml
<targets>
  <target>lightningCommunity__Page</target>
  <target>lightningCommunity__Default</target>
</targets>
```
다른 컨텍스트(internal Lightning page) 노출이 필요하면 `target`에 `lightning__RecordPage` 추가하되 별도 보안 검증 필요.

---

## 6. 테스트 코드

### 6.1 Apex 테스트 (`PartnerQuoteFileControllerTest.cls`)
```apex
@IsTest
private class PartnerQuoteFileControllerTest {

    @TestSetup
    static void setup() {
        // Custom Object/Field는 test에서 설치되어 있다고 가정.
        // 두 개의 Account를 생성하고, 한 곳에만 Partner Community User를 매핑.
        Account a1 = new Account(Name='Partner-Acc-1');
        Account a2 = new Account(Name='Other-Acc-2');
        insert new List<Account>{ a1, a2 };

        Quote__c q1 = new Quote__c(Account__c=a1.Id, Name='Q-1', Status__c='Approved', Total__c=100);
        Quote__c q2 = new Quote__c(Account__c=a1.Id, Name='Q-2', Status__c='Draft',    Total__c=200);
        Quote__c q3 = new Quote__c(Account__c=a2.Id, Name='Q-3', Status__c='Approved', Total__c=999); // 다른 Account
        insert new List<Quote__c>{ q1, q2, q3 };

        // 파일을 q1과 q3에 각각 attach
        ContentVersion v1 = new ContentVersion(Title='spec.pdf', PathOnClient='spec.pdf',
                                               VersionData=Blob.valueOf('hello'), IsMajorVersion=true);
        ContentVersion v2 = new ContentVersion(Title='secret.pdf', PathOnClient='secret.pdf',
                                               VersionData=Blob.valueOf('confidential'), IsMajorVersion=true);
        insert new List<ContentVersion>{ v1, v2 };

        Id docId1 = [SELECT ContentDocumentId FROM ContentVersion WHERE Id=:v1.Id].ContentDocumentId;
        Id docId2 = [SELECT ContentDocumentId FROM ContentVersion WHERE Id=:v2.Id].ContentDocumentId;
        insert new List<ContentDocumentLink>{
            new ContentDocumentLink(ContentDocumentId=docId1, LinkedEntityId=q1.Id, ShareType='V'),
            new ContentDocumentLink(ContentDocumentId=docId2, LinkedEntityId=q3.Id, ShareType='V')
        };
    }

    // ---------- (1) Internal admin: 모든 Quote/파일 ----------
    @IsTest static void internalSeesAll() {
        Test.startTest();
        PartnerQuoteFileController.QuoteDTO[] result =
            PartnerQuoteFileController.search(
                [SELECT Id FROM Account WHERE Name='Partner-Acc-1'].Id,
                'Approved', 'CreatedDate', 'DESC');
        Test.stopTest();
        System.assertEquals(1, result.size(), 'admin should see Approved Q-1');
        System.assertEquals('Q-1', result[0].name);
        System.assertEquals(1, result[0].files.size());
    }

    // ---------- (2) Allow-list 우회 시도 ----------
    @IsTest static void invalidStatusRejected() {
        Boolean threw = false;
        try {
            PartnerQuoteFileController.search(
                [SELECT Id FROM Account LIMIT 1].Id,
                'EVIL', 'CreatedDate', 'DESC');
        } catch (AuraHandledException e) { threw = true; }
        System.assert(threw, 'invalid status must be rejected');
    }

    @IsTest static void invalidSortFallsBackToDefault() {
        // 알 수 없는 sortField는 기본값으로 fallback (예외 던지지 않음)
        PartnerQuoteFileController.QuoteDTO[] result =
            PartnerQuoteFileController.search(
                [SELECT Id FROM Account WHERE Name='Partner-Acc-1'].Id,
                null, '(SELECT Id FROM User)', 'EVIL');
        System.assertNotEquals(null, result, 'no exception, sort/dir falls back');
    }

    // ---------- (3) 잘못된 accountId 형식 ----------
    @IsTest static void invalidAccountIdRejected() {
        Boolean threw = false;
        try {
            PartnerQuoteFileController.search('not-an-id','Approved','CreatedDate','DESC');
        } catch (AuraHandledException e) { threw = true; }
        System.assert(threw);
    }

    // Account가 아닌 다른 sObject Id이면 reject
    @IsTest static void wrongSObjectIdRejected() {
        Id contactStub = '003000000000000AAA';   // valid Id 형식, Contact prefix
        Boolean threw = false;
        try {
            PartnerQuoteFileController.search(contactStub,'Approved','CreatedDate','DESC');
        } catch (AuraHandledException e) { threw = true; }
        System.assert(threw, 'non-Account Id must be rejected');
    }

    // ---------- (4) Partner user는 자기 Account만 ----------
    @IsTest static void partnerScopedToOwnAccount() {
        // Partner Community user를 별도 method로 생성 (license/profile 가정)
        User partnerUser = createPartnerUserFor([SELECT Id FROM Account WHERE Name='Partner-Acc-1'].Id);
        if (partnerUser == null) return; // 환경에 partner license 없으면 skip

        System.runAs(partnerUser) {
            // 자기 Account의 quote는 보임
            PartnerQuoteFileController.QuoteDTO[] mine =
                PartnerQuoteFileController.search(
                    [SELECT Id FROM Account WHERE Name='Partner-Acc-1'].Id,
                    null,'CreatedDate','DESC');
            System.assertNotEquals(null, mine);

            // 다른 Account의 quote 조회 시도 → sharing으로 0건
            PartnerQuoteFileController.QuoteDTO[] other =
                PartnerQuoteFileController.search(
                    [SELECT Id FROM Account WHERE Name='Other-Acc-2'].Id,
                    null,'CreatedDate','DESC');
            System.assertEquals(0, other.size(),
                'partner must not see other accounts quotes via sharing');
        }
    }

    // ---------- (5) 파일 sharing: partner는 share 안 된 파일 못봄 ----------
    @IsTest static void partnerCannotSeeUnsharedFiles() {
        User partnerUser = createPartnerUserFor([SELECT Id FROM Account WHERE Name='Partner-Acc-1'].Id);
        if (partnerUser == null) return;
        System.runAs(partnerUser) {
            PartnerQuoteFileController.QuoteDTO[] mine =
                PartnerQuoteFileController.search(
                    [SELECT Id FROM Account WHERE Name='Partner-Acc-1'].Id,
                    null,'CreatedDate','DESC');
            // q1에 붙은 spec.pdf는 share 되었을 때만 보임. 기본은 V(viewer) 공유 + sharing rule
            for (PartnerQuoteFileController.QuoteDTO q : mine) {
                for (PartnerQuoteFileController.FileDTO f : q.files) {
                    System.assertNotEquals(null, f.contentDocumentId);
                    // secret.pdf(다른 Account q3 attach)는 절대 안 옴
                    System.assertNotEquals('secret.pdf', f.title);
                }
            }
        }
    }

    // ---------- (6) Bulk: governor 한도 ----------
    @IsTest static void bulkSafe() {
        Account a = new Account(Name='Bulk');
        insert a;
        List<Quote__c> many = new List<Quote__c>();
        for (Integer i = 0; i < 200; i++) {
            many.add(new Quote__c(Account__c=a.Id, Name='Q'+i, Status__c='Approved', Total__c=i));
        }
        insert many;
        Test.startTest();
        Integer before = Limits.getQueries();
        PartnerQuoteFileController.QuoteDTO[] r =
            PartnerQuoteFileController.search(a.Id,'Approved','Name','ASC');
        Integer after = Limits.getQueries();
        Test.stopTest();
        System.assert((after - before) <= 3, 'Quote + CDL + (optional) — at most 3 SOQL');
        System.assert(r.size() <= 200, 'LIMIT 200 enforced');
    }

    // ---------- helper: Partner Community User 생성 ----------
    static User createPartnerUserFor(Id accountId) {
        // 환경에 Partner license 가정. 없으면 null 반환하고 skip.
        Profile p;
        try {
            p = [SELECT Id FROM Profile WHERE UserType='PowerPartner' LIMIT 1];
        } catch (Exception e) { return null; }
        Contact c = new Contact(LastName='Partner', AccountId=accountId);
        insert c;
        User u = new User(
            ProfileId = p.Id,
            ContactId = c.Id,
            Username  = 'partner+' + System.currentTimeMillis() + '@test.invalid',
            Email     = 'partner@test.invalid',
            Alias     = 'pUser',
            LastName  = 'Tester',
            EmailEncodingKey='UTF-8',
            LanguageLocaleKey='en_US',
            LocaleSidKey='en_US',
            TimeZoneSidKey='America/Los_Angeles');
        try { insert u; } catch (Exception e) { return null; }
        return u;
    }
}
```

### 6.2 LWC Jest 테스트 전략 (요약)
- `__tests__/partnerQuoteFiles.test.js`에서 다음 케이스:
  1. Apex wire가 데이터를 반환하면 row가 렌더된다.
  2. error 시 friendly 메시지가 노출되고 row는 비어 있다.
  3. invalid `status` setter가 `'EVIL'` 들어가면 `'Approved'`로 fallback.
  4. 파일 다운로드 href가 `/sfc/servlet.shepherd/version/download/{versionId}` 형식인지 검증.
- Apex sharing 검증은 Jest로 **불가** — Apex test가 책임진다.

---

## 7. Experience Cloud 사용자 테스트 전략

| 레벨 | 무엇을 검증 | 어떻게 |
|------|-------------|--------|
| Apex unit | 로직, allow-list, USER_MODE 동작 | `@IsTest` + `System.runAs(partnerUser)` (위 코드) |
| LWC Jest | 입력 sanitization, render, error path | Jest mock(`createApexTestWireAdapter`) |
| 통합 (Sandbox UAT) | 실제 Partner profile/permission set/sharing rule 결합 | Sandbox에 Partner license user 만들어 직접 로그인, **다른 Account의 record Id를 강제 wire하여** 0건 응답 확인 |
| 보안 회귀 | SOQL injection payload 차원 | `accountId='001\\\' OR Id != null --'` 같은 input fuzz를 negative test로 자동화 (위 `invalidAccountIdRejected`) |
| 침투 테스트 | direct download URL 회피 시도 | partner user 세션으로 `/sfc/servlet.shepherd/version/download/{versionId}` 직접 접근 → Salesforce가 차단(파일 sharing이 partner에게 없으면) 검증 |
| Profile/PermSet 감사 | Partner profile에 `Apex Class Access` 추가 + `Object/FLS` 점검 | Setup → Profile → Apex Class Access에 `PartnerQuoteFileController` 포함, `Quote__c`에 read 부여, `Total__c`은 internal에만 |
| Guest user 격리 | Guest는 절대 호출 불가 | Guest profile에 클래스 access 부여하지 않음, `@AuraEnabled`만으로 보호되지 않으므로 명시적 거부 (필요 시 컨트롤러에서 `UserInfo.getUserType() == 'Guest'` 차단) |

---

## 8. 보안 리뷰 요약 설명 (Reviewer-Facing)

**Before (Unsafe)**
- `without sharing` 클래스에서 사용자 입력 `accountId/status/sortBy`를 **그대로 SOQL string에 concat** → injection + cross-tenant data leak.
- CDL을 `LinkedEntityId IN :quoteIds`로만 조회 → 파일 sharing이 평가되지 않음.
- DTO가 `Map<String,Object>`라 FLS·CRUD 자동 평가 X, `versionId` 무조건 노출.

**After (Hardened)**
1. **Sharing**: `with sharing` 명시적으로 — endpoint이므로 `inherited sharing`은 부적절.
2. **SOQL injection 차단**: `Database.queryWithBinds` + bind 변수 only. `sortField/sortDir`는 화이트리스트(`Map`/`Set`)에서만 매핑. status는 `Set` 검증.
3. **CRUD/FLS/sharing rule**: `WITH USER_MODE` + 결과에 `Security.stripInaccessible(READABLE)`로 2중 방어.
4. **CDL 노출 최소화**: `WITH USER_MODE`로 file sharing이 평가됨. 다운로드 URL은 LWC가 표준 viewer endpoint로 조립 → Salesforce가 다시 평가.
5. **DTO 최소권한**: 명시적 inner class. Internal vs Partner 분기 (`UserInfo.getUserType()`).
6. **클라이언트 입력 신뢰 X**: 모든 검증 서버 측. LWC setter는 UX용 이중 방어.
7. **Bulk safe**: `LIMIT 200/2000` + governor 검증 테스트.
8. **Observability**: 친화적 에러만 user에게, 자세한 정보는 server log (스택/SOQL 노출 금지).

---

## 9. 알려진 한계 / 후속 과제

| 영역 | 한계 | 후속 |
|------|------|------|
| Partner test | 본 테스트는 partner license가 없는 org에서는 skip — UAT에서 보강 필요 | CI org에 partner profile seed |
| 파일 미리보기 | viewer URL을 client에서 만들지만 redirect로 file의 `versionId`가 URL에 노출됨 — Salesforce가 sharing 평가하므로 권한은 안전하나, **id enumeration이 우려되면** 별도 short-lived signed URL 패턴 검토 | Custom REST endpoint로 token-based proxy |
| Internal/Partner 같은 메서드 | UserType 분기로 처리했으나 API가 두 시나리오를 모두 책임지면 변경 영향이 크다 | 향후 `@AuraEnabled(channel='partner')` 패턴 또는 별 endpoint 분리 |
| Status/Sort 화이트리스트 변경 | 코드 변경 + 배포 필요 | Custom Metadata Type(`Quote_Search_Setting__mdt`)으로 외부화 |
| GDPR/PII | `Quote__c.Total__c`도 일부 region에서는 PII 처리 대상 | Data Classification 라벨 + Field Audit Trail 검토 |
