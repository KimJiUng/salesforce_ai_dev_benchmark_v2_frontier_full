@IsTest(IsParallel=true)
private class CaseSlaCalculatorTest {

    private static CaseSlaCalculator.Request req(String priority, Datetime created) {
        CaseSlaCalculator.Request r = new CaseSlaCalculator.Request();
        r.caseId      = '500000000000001AAA';
        r.priority    = priority;
        r.createdDate = created;
        return r;
    }

    @IsTest
    static void high_priority_appliesTwoAndEightHours() {
        Datetime t = Datetime.newInstanceGmt(2026, 1, 1, 0, 0, 0);
        List<CaseSlaCalculator.Response> outs =
            CaseSlaCalculator.calculate(new List<CaseSlaCalculator.Request>{ req('High', t) });
        System.assertEquals(t.addHours(2), outs[0].targetResponseAt);
        System.assertEquals(t.addHours(8), outs[0].targetResolutionAt);
        System.assertEquals(null, outs[0].warning);
    }

    @IsTest
    static void medium_priority_appliesFourAndTwentyFour() {
        Datetime t = Datetime.newInstanceGmt(2026, 1, 1, 0, 0, 0);
        List<CaseSlaCalculator.Response> outs =
            CaseSlaCalculator.calculate(new List<CaseSlaCalculator.Request>{ req('Medium', t) });
        System.assertEquals(t.addHours(4),  outs[0].targetResponseAt);
        System.assertEquals(t.addHours(24), outs[0].targetResolutionAt);
    }

    @IsTest
    static void low_or_other_appliesEightAndFortyEight() {
        Datetime t = Datetime.newInstanceGmt(2026, 1, 1, 0, 0, 0);
        List<CaseSlaCalculator.Response> outs = CaseSlaCalculator.calculate(
            new List<CaseSlaCalculator.Request>{ req('Low', t), req(null, t) }
        );
        System.assertEquals(t.addHours(8),  outs[0].targetResponseAt);
        System.assertEquals(t.addHours(48), outs[0].targetResolutionAt);
        System.assertEquals(t.addHours(8),  outs[1].targetResponseAt);
        System.assertEquals(t.addHours(48), outs[1].targetResolutionAt);
    }

    @IsTest
    static void unknownPriority_warns() {
        Datetime t = Datetime.newInstanceGmt(2026, 1, 1, 0, 0, 0);
        List<CaseSlaCalculator.Response> outs = CaseSlaCalculator.calculate(
            new List<CaseSlaCalculator.Request>{ req('XXX', t) }
        );
        System.assertNotEquals(null, outs[0].warning);
    }

    @IsTest
    static void missingCaseId_returnsRowWithWarning_noThrow() {
        CaseSlaCalculator.Request r = new CaseSlaCalculator.Request();
        r.priority = 'High';
        r.createdDate = Datetime.now();
        List<CaseSlaCalculator.Response> outs =
            CaseSlaCalculator.calculate(new List<CaseSlaCalculator.Request>{ r });
        System.assertEquals(1, outs.size());
        System.assertNotEquals(null, outs[0].warning);
    }

    @IsTest
    static void preservesInputOrder_inBulk() {
        List<CaseSlaCalculator.Request> ins = new List<CaseSlaCalculator.Request>();
        Datetime base = Datetime.newInstanceGmt(2026, 1, 1, 0, 0, 0);
        for (Integer i = 0; i < 200; i++) {
            CaseSlaCalculator.Request r = new CaseSlaCalculator.Request();
            r.caseId      = ('500000000000' + String.valueOf(1000 + i)).right(15) + 'AAA';
            r.priority    = (Math.mod(i, 3) == 0) ? 'High' : (Math.mod(i, 3) == 1 ? 'Medium' : 'Low');
            r.createdDate = base.addMinutes(i);
            ins.add(r);
        }
        List<CaseSlaCalculator.Response> outs = CaseSlaCalculator.calculate(ins);
        System.assertEquals(ins.size(), outs.size());
        for (Integer i = 0; i < ins.size(); i++) {
            System.assertEquals(ins[i].caseId, outs[i].caseId);
        }
    }

    @IsTest
    static void businessHours_branch_resolvesViaSoql() {
        // Use the org's default BusinessHours, which exists in any test context.
        BusinessHours bh = [SELECT Id FROM BusinessHours WHERE IsDefault = true LIMIT 1];
        Datetime t = Datetime.newInstanceGmt(2026, 1, 1, 14, 0, 0); // mid-day UTC

        CaseSlaCalculator.Request r = req('High', t);
        r.businessHoursId = bh.Id;

        List<CaseSlaCalculator.Response> outs =
            CaseSlaCalculator.calculate(new List<CaseSlaCalculator.Request>{ r });

        System.assertNotEquals(null, outs[0].targetResponseAt);
        System.assertNotEquals(null, outs[0].targetResolutionAt);
        // Resolution must be later than response.
        System.assert(outs[0].targetResolutionAt > outs[0].targetResponseAt);
    }
}
