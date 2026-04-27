@IsTest
private class ContactSearchControllerTest {

    @TestSetup static void setup() {
        Account a = new Account(Name='ACME'); insert a;
        List<Contact> cs = new List<Contact>();
        cs.add(new Contact(FirstName='Alice', LastName='Anderson', Email='a@x.com', AccountId=a.Id));
        cs.add(new Contact(FirstName='Bob',   LastName='Brown',    Email='b@x.com', AccountId=a.Id));
        cs.add(new Contact(FirstName='Carol', LastName='Carter',   Email='c@x.com', AccountId=a.Id));
        cs.add(new Contact(FirstName='Dan',   LastName='Smith_50%',Email='d_pct@x.com', AccountId=a.Id));   // wildcard 포함
        insert cs;
    }

    // ---------- 1) Happy path ----------
    @IsTest static void happy() {
        Test.startTest();
        List<ContactSearchController.ContactDTO> out =
            ContactSearchController.search('Anderson', 'LastName', 'ASC');
        Test.stopTest();
        System.assertEquals(1, out.size());
        System.assertEquals('Anderson', out[0].lastName);
    }

    // ---------- 2) Default sort (invalid sortBy → fallback) ----------
    @IsTest static void invalidSortFallsBack() {
        Test.startTest();
        List<ContactSearchController.ContactDTO> out =
            ContactSearchController.search('', '(SELECT Id FROM User)', 'EVIL');
        Test.stopTest();
        System.assertNotEquals(null, out);
        // exception 없이 결과 반환되어야 함 (fallback 'LastName ASC')
    }

    // ---------- 3) Allow-list sort 4종 모두 동작 ----------
    @IsTest static void allowedSorts() {
        for (String s : new List<String>{'LastName','FirstName','Email','CreatedDate'}) {
            ContactSearchController.search('', s, 'ASC');
            ContactSearchController.search('', s, 'DESC');
        }
        // 예외 없이 4*2 호출 통과
    }

    // ---------- 4) SOQL injection 시도 차단 ----------
    @IsTest static void injectionAttempt() {
        // sortBy로 trick: ORDER BY LastName; UPDATE Contact SET ... 시도
        List<ContactSearchController.ContactDTO> out =
            ContactSearchController.search('A', "LastName ASC, (SELECT Id FROM Account)", 'ASC');
        // fallback 'LastName ASC'로 안전 처리되어 결과 반환
        System.assertNotEquals(null, out);
    }

    // ---------- 5) LIKE wildcard escape ----------
    @IsTest static void wildcardEscape() {
        // term이 '50%'면 '50' 뒤에 임의 문자열 매칭이 아니라, 정확히 '50%' 들어간 record만
        List<ContactSearchController.ContactDTO> out =
            ContactSearchController.search('50%', 'LastName', 'ASC');
        // 'Smith_50%' 의 LastName이 '50%'을 literal로 포함 → 매칭
        Boolean found = false;
        for (ContactSearchController.ContactDTO d : out) {
            if (d.lastName == 'Smith_50%') found = true;
        }
        System.assert(found, 'literal wildcard should be matched');
    }

    // ---------- 6) Term too long ----------
    @IsTest static void termTooLong() {
        String tooLong = '';
        for (Integer i = 0; i < 100; i++) tooLong += 'x';
        Boolean threw = false;
        try {
            ContactSearchController.search(tooLong, 'LastName', 'ASC');
        } catch (AuraHandledException e) { threw = true; }
        System.assert(threw);
    }

    // ---------- 7) null term ----------
    @IsTest static void nullTerm() {
        List<ContactSearchController.ContactDTO> out =
            ContactSearchController.search(null, 'LastName', 'ASC');
        // null → '' → 모든 contact 반환 (LIMIT 50 내)
        System.assert(out.size() >= 4);
    }

    // ---------- 8) DTO만 반환 (SObject 누설 X) ----------
    @IsTest static void dtoOnly() {
        List<ContactSearchController.ContactDTO> out =
            ContactSearchController.search('Bob', 'LastName', 'ASC');
        System.assertEquals(1, out.size());
        // 확인: Account 등 다른 필드가 DTO에 없음 (컴파일 시점에 강제됨)
        System.assertNotEquals(null, out[0].id);
    }

    // ---------- 9) FLS 차단 시 row 누락 (시뮬: low-perm user) ----------
    @IsTest static void lowPermUserSeesNothingOrLimited() {
        // standard test로는 정확한 FLS 차단 검증이 어렵지만, 호출 자체가 throw하지 않는 것은 검증
        Profile p = [SELECT Id FROM Profile WHERE Name='Standard User' LIMIT 1];
        User u = new User(
            ProfileId=p.Id, Username='lp+'+System.currentTimeMillis()+'@test.invalid',
            Email='lp@test.invalid', Alias='lp', LastName='LP',
            EmailEncodingKey='UTF-8', LanguageLocaleKey='en_US',
            LocaleSidKey='en_US', TimeZoneSidKey='America/Los_Angeles');
        try { insert u; } catch (Exception e) { return; }
        System.runAs(u) {
            List<ContactSearchController.ContactDTO> out =
                ContactSearchController.search('A', 'LastName', 'ASC');
            System.assertNotEquals(null, out);
        }
    }
}
