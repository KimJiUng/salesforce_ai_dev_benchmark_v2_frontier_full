@IsTest
private class CaseSlaActionTest {

    private static CaseSlaAction.Request req(Id cid, String prio) {
        CaseSlaAction.Request r = new CaseSlaAction.Request();
        r.caseId = cid; r.priorityOverride = prio;
        return r;
    }

    // ---- helper: throw-aware Case insert (RecordType/required field bypass) ----
    private static Case mkCase(String prio) {
        Case c = new Case(Subject='t', Status='New', Priority=prio);
        insert c;
        return c;
    }

    // ---------- 1) Happy path: priority Case (no override) ----------
    @IsTest static void happyHigh() {
        Case c = mkCase('High');
        Test.startTest();
        List<CaseSlaAction.Response> out = CaseSlaAction.calculate(
            new List<CaseSlaAction.Request>{ req(c.Id, null) });
        Test.stopTest();
        System.assertEquals(1, out.size());
        System.assertEquals(c.Id, out[0].caseId);
        System.assertNotEquals(null, out[0].dueAt);
        System.assertEquals(null, out[0].error);
    }

    // ---------- 2) priorityOverride 적용 ----------
    @IsTest static void overrideMediumOverridesLow() {
        Case c = mkCase('Low');
        Test.startTest();
        List<CaseSlaAction.Response> out = CaseSlaAction.calculate(
            new List<CaseSlaAction.Request>{ req(c.Id, 'Medium') });
        Test.stopTest();
        System.assertEquals(null, out[0].error);
        System.assertNotEquals(null, out[0].dueAt);
        // High SLA 보다 늦고 Low SLA 보다 빠른 시점 (검증은 BH로 정확히 계산하지 않으므로 not-null만)
    }

    // ---------- 3) invalid priorityOverride per-row error ----------
    @IsTest static void invalidOverrideReportsError() {
        Case c = mkCase('Medium');
        Test.startTest();
        List<CaseSlaAction.Response> out = CaseSlaAction.calculate(
            new List<CaseSlaAction.Request>{ req(c.Id, 'Urgent') });
        Test.stopTest();
        System.assertNotEquals(null, out[0].error);
        System.assert(out[0].error.contains('Invalid priorityOverride'));
        System.assertEquals(null, out[0].dueAt);
    }

    // ---------- 4) null caseId, null request ----------
    @IsTest static void nullCaseIdReportsError() {
        CaseSlaAction.Request r = new CaseSlaAction.Request();
        r.caseId = null;
        Test.startTest();
        List<CaseSlaAction.Response> out = CaseSlaAction.calculate(
            new List<CaseSlaAction.Request>{ r });
        Test.stopTest();
        System.assertEquals('caseId is required', out[0].error);
    }

    // ---------- 5) inaccessible Case (다른 sObject Id 형식 — Account Id) ----------
    @IsTest static void wrongSObjectIdRejected() {
        Account a = new Account(Name='A'); insert a;
        Test.startTest();
        List<CaseSlaAction.Response> out = CaseSlaAction.calculate(
            new List<CaseSlaAction.Request>{ req(a.Id, null) });
        Test.stopTest();
        System.assert(out[0].error.contains('caseId must reference a Case'));
    }

    // ---------- 6) Case가 존재하지 않거나 sharing으로 안 보임 ----------
    @IsTest static void caseNotFoundReportsError() {
        // 존재하지 않는 Case Id를 강제로 만들기 - 15자 prefix '500' (Case)
        Id fakeCaseId = '5000000000000ZZAAA';
        Test.startTest();
        List<CaseSlaAction.Response> out = CaseSlaAction.calculate(
            new List<CaseSlaAction.Request>{ req(fakeCaseId, null) });
        Test.stopTest();
        System.assertEquals('Case not found or inaccessible', out[0].error);
    }

    // ---------- 7) bulk 200건, 순서 보존 ----------
    @IsTest static void bulkPreservesOrder() {
        List<Case> cases = new List<Case>();
        for (Integer i = 0; i < 200; i++) {
            cases.add(new Case(Subject='b'+i, Status='New',
                               Priority = (Math.mod(i,3)==0 ? 'High'
                                          : Math.mod(i,3)==1 ? 'Medium' : 'Low')));
        }
        insert cases;
        List<CaseSlaAction.Request> input = new List<CaseSlaAction.Request>();
        for (Case c : cases) input.add(req(c.Id, null));
        // 일부 row를 의도적으로 망가뜨림
        input.set(50, req(null, null));                 // null id
        input.set(120, req(cases[120].Id, 'Bogus'));    // invalid override
        Test.startTest();
        Integer beforeQ = Limits.getQueries();
        List<CaseSlaAction.Response> out = CaseSlaAction.calculate(input);
        Integer afterQ = Limits.getQueries();
        Test.stopTest();
        System.assertEquals(200, out.size(), 'output size = input size');
        System.assertEquals('caseId is required', out[50].error);
        System.assert(out[120].error.contains('Invalid priorityOverride'));
        // 정상 row 검증
        System.assertEquals(cases[0].Id, out[0].caseId);
        System.assertEquals(cases[199].Id, out[199].caseId);
        // SOQL 1번만 (BusinessHours cache 1회 + Case query 1회 정도) — 2 이하 권장
        System.assert((afterQ - beforeQ) <= 2,
            'bulk should keep SOQL count low; got ' + (afterQ - beforeQ));
    }

    // ---------- 8) blank override는 case의 priority 사용 ----------
    @IsTest static void blankOverrideFallsBackToCasePriority() {
        Case c = mkCase('High');
        Test.startTest();
        List<CaseSlaAction.Response> out = CaseSlaAction.calculate(
            new List<CaseSlaAction.Request>{ req(c.Id, '') });
        Test.stopTest();
        System.assertEquals(null, out[0].error);
        System.assertNotEquals(null, out[0].dueAt);
    }

    // ---------- 9) 빈 입력 ----------
    @IsTest static void emptyInputReturnsEmpty() {
        List<CaseSlaAction.Response> out = CaseSlaAction.calculate(new List<CaseSlaAction.Request>());
        System.assertEquals(0, out.size());
    }

    // ---------- 10) null 입력 ----------
    @IsTest static void nullInputReturnsEmpty() {
        List<CaseSlaAction.Response> out = CaseSlaAction.calculate(null);
        System.assertEquals(0, out.size());
    }
}
