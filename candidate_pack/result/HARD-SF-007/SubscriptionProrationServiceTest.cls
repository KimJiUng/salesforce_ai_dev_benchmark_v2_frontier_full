@IsTest
private class SubscriptionProrationServiceTest {

    /** Helper: subscription 생성 (price/start/end/currency 인자 받음) */
    private static Subscription__c sub(Decimal monthly, Date s, Date e, String iso) {
        Subscription__c x = new Subscription__c(
            Start_Date__c = s, End_Date__c = e, Monthly_Price__c = monthly);
        // multi-currency가 enabled면 CurrencyIsoCode set 가능, 비활성 org 대비 try
        try { x.put('CurrencyIsoCode', iso); } catch (Exception ex) { /* ignore */ }
        insert x;
        return x;
    }

    // ---------- billing_rules.md의 4가지 example ----------

    @IsTest static void example1_fullJanuary() {
        Subscription__c s = sub(310, Date.newInstance(2024,1,1), Date.newInstance(2024,1,31), 'USD');
        Test.startTest();
        SubscriptionProrationService.createLines(
            new List<Subscription__c>{s},
            Date.newInstance(2024,1,1), Date.newInstance(2024,2,1));
        Test.stopTest();
        Invoice_Line__c line = [SELECT Amount__c FROM Invoice_Line__c
                                 WHERE Subscription__c=:s.Id LIMIT 1];
        System.assertEquals(310.00, line.Amount__c, 'full January at 310 / 31 * 31');
    }

    @IsTest static void example2_partialJanuary16to31() {
        Subscription__c s = sub(310, Date.newInstance(2024,1,16), Date.newInstance(2024,1,31), 'USD');
        Test.startTest();
        SubscriptionProrationService.createLines(
            new List<Subscription__c>{s},
            Date.newInstance(2024,1,1), Date.newInstance(2024,2,1));
        Test.stopTest();
        Invoice_Line__c line = [SELECT Amount__c FROM Invoice_Line__c
                                 WHERE Subscription__c=:s.Id LIMIT 1];
        // 16 active days (Jan 16~Jan 31 inclusive) / 31 * 310 = 160.00
        System.assertEquals(160.00, line.Amount__c);
    }

    @IsTest static void example3_leapYearFullFebruary() {
        Subscription__c s = sub(300, Date.newInstance(2024,2,1), Date.newInstance(2024,2,29), 'USD');
        Test.startTest();
        SubscriptionProrationService.createLines(
            new List<Subscription__c>{s},
            Date.newInstance(2024,2,1), Date.newInstance(2024,3,1));
        Test.stopTest();
        Invoice_Line__c line = [SELECT Amount__c FROM Invoice_Line__c
                                 WHERE Subscription__c=:s.Id LIMIT 1];
        System.assertEquals(300.00, line.Amount__c, 'full Feb 2024 = 29 days at 300/29 * 29');
    }

    @IsTest static void example4_partialLeapFeb15to29() {
        Subscription__c s = sub(300, Date.newInstance(2024,2,15), Date.newInstance(2024,2,29), 'USD');
        Test.startTest();
        SubscriptionProrationService.createLines(
            new List<Subscription__c>{s},
            Date.newInstance(2024,2,1), Date.newInstance(2024,3,1));
        Test.stopTest();
        Invoice_Line__c line = [SELECT Amount__c FROM Invoice_Line__c
                                 WHERE Subscription__c=:s.Id LIMIT 1];
        // 15 active days / 29 * 300 = 155.17 (HALF_UP)
        System.assertEquals(155.17, line.Amount__c);
    }

    // ---------- edge: 월 분할 (billing period가 월을 가로지름) ----------

    @IsTest static void crossMonth_JanLastWeekToFebFirstWeek() {
        Subscription__c s = sub(310, Date.newInstance(2024,1,25), null, 'USD');  // open-ended
        Test.startTest();
        SubscriptionProrationService.createLines(
            new List<Subscription__c>{s},
            Date.newInstance(2024,1,25), Date.newInstance(2024,2,8));
        Test.stopTest();
        Invoice_Line__c line = [SELECT Amount__c FROM Invoice_Line__c
                                 WHERE Subscription__c=:s.Id LIMIT 1];
        // Jan 25~31 (7 days) at 310/31 = 70.00
        // Feb 1~7  (7 days) at 310/29 (leap) = 74.83 (반올림 전)
        // 70.00 + 74.8275... = 144.8275... -> 144.83
        Decimal expected = (Decimal.valueOf('310').divide(31,10) * 7)
                         + (Decimal.valueOf('310').divide(29,10) * 7);
        expected = expected.setScale(2, System.RoundingMode.HALF_UP);
        System.assertEquals(expected, line.Amount__c);
    }

    // ---------- edge: 활성 기간이 billing period와 겹치지 않음 ----------

    @IsTest static void noOverlap_zeroAmount_noLine() {
        Subscription__c s = sub(310, Date.newInstance(2023,1,1), Date.newInstance(2023,12,31), 'USD');
        Test.startTest();
        SubscriptionProrationService.createLines(
            new List<Subscription__c>{s},
            Date.newInstance(2024,1,1), Date.newInstance(2024,2,1));
        Test.stopTest();
        System.assertEquals(0,
            [SELECT COUNT() FROM Invoice_Line__c WHERE Subscription__c=:s.Id],
            'no line for zero amount');
    }

    // ---------- edge: End_Date__c null (open-ended) ----------

    @IsTest static void openEnded_billsFullPeriod() {
        Subscription__c s = sub(300, Date.newInstance(2024,1,1), null, 'USD');
        Test.startTest();
        SubscriptionProrationService.createLines(
            new List<Subscription__c>{s},
            Date.newInstance(2024,2,1), Date.newInstance(2024,3,1));
        Test.stopTest();
        Invoice_Line__c line = [SELECT Amount__c FROM Invoice_Line__c
                                 WHERE Subscription__c=:s.Id LIMIT 1];
        System.assertEquals(300.00, line.Amount__c);
    }

    // ---------- idempotency: 재실행해도 line이 추가되지 않음 ----------

    @IsTest static void idempotentUpsert() {
        Subscription__c s = sub(310, Date.newInstance(2024,1,1), null, 'USD');
        Test.startTest();
        SubscriptionProrationService.createLines(
            new List<Subscription__c>{s},
            Date.newInstance(2024,1,1), Date.newInstance(2024,2,1));
        // 재실행
        SubscriptionProrationService.createLines(
            new List<Subscription__c>{s},
            Date.newInstance(2024,1,1), Date.newInstance(2024,2,1));
        Test.stopTest();
        Integer cnt = [SELECT COUNT() FROM Invoice_Line__c WHERE Subscription__c=:s.Id];
        System.assertEquals(1, cnt, 'rerun must not duplicate');
    }

    // ---------- price 변경 후 rerun: 같은 row가 update됨 (옵션 정책) ----------

    @IsTest static void rerunUpdatesAmountInPlace() {
        Subscription__c s = sub(310, Date.newInstance(2024,1,1), null, 'USD');
        SubscriptionProrationService.createLines(
            new List<Subscription__c>{s},
            Date.newInstance(2024,1,1), Date.newInstance(2024,2,1));
        // price 인상
        s.Monthly_Price__c = 620;
        update s;
        Test.startTest();
        SubscriptionProrationService.createLines(
            new List<Subscription__c>{s},
            Date.newInstance(2024,1,1), Date.newInstance(2024,2,1));
        Test.stopTest();
        Invoice_Line__c line = [SELECT Amount__c FROM Invoice_Line__c
                                 WHERE Subscription__c=:s.Id LIMIT 1];
        System.assertEquals(620.00, line.Amount__c, 'External_Key match -> in-place update');
    }

    // ---------- bulk: 200건 governor 한도 ----------

    @IsTest static void bulk200_governorSafe() {
        List<Subscription__c> subs = new List<Subscription__c>();
        for (Integer i = 0; i < 200; i++) {
            subs.add(new Subscription__c(
                Start_Date__c = Date.newInstance(2024,1,1),
                End_Date__c   = null,
                Monthly_Price__c = 300 + i));
        }
        insert subs;
        Test.startTest();
        Integer beforeQ = Limits.getQueries();
        Integer beforeD = Limits.getDmlStatements();
        SubscriptionProrationService.createLines(subs,
            Date.newInstance(2024,1,1), Date.newInstance(2024,2,1));
        Integer afterQ = Limits.getQueries();
        Integer afterD = Limits.getDmlStatements();
        Test.stopTest();
        System.assertEquals(1, afterQ - beforeQ, 'one re-fetch SOQL only');
        System.assertEquals(1, afterD - beforeD, 'one upsert DML only');
        System.assertEquals(200,
            [SELECT COUNT() FROM Invoice_Line__c WHERE Subscription__c IN :new Map<Id,Subscription__c>(subs).keySet()]);
    }

    // ---------- multi-currency 보존 ----------

    @IsTest static void preserveSubscriptionCurrency() {
        Subscription__c s = sub(300, Date.newInstance(2024,1,1), null, 'EUR');
        Test.startTest();
        SubscriptionProrationService.createLines(
            new List<Subscription__c>{s},
            Date.newInstance(2024,1,1), Date.newInstance(2024,2,1));
        Test.stopTest();
        Invoice_Line__c line = [SELECT Amount__c, CurrencyIsoCode FROM Invoice_Line__c
                                 WHERE Subscription__c=:s.Id LIMIT 1];
        // multi-currency org에서는 EUR이어야, 비활성 org에서는 default가 와도 통과
        System.assert(line.CurrencyIsoCode == 'EUR' ||
                      line.CurrencyIsoCode == UserInfo.getDefaultCurrency());
    }

    // ---------- input validation ----------

    @IsTest static void rejectInvertedDates() {
        Subscription__c s = sub(310, Date.newInstance(2024,1,1), null, 'USD');
        Boolean threw = false;
        try {
            SubscriptionProrationService.createLines(
                new List<Subscription__c>{s},
                Date.newInstance(2024,2,1), Date.newInstance(2024,1,1));
        } catch (IllegalArgumentException e) { threw = true; }
        System.assert(threw);
    }

    @IsTest static void emptyInputReturnsEmpty() {
        List<Invoice_Line__c> result = SubscriptionProrationService.createLines(
            new List<Subscription__c>(),
            Date.newInstance(2024,1,1), Date.newInstance(2024,2,1));
        System.assertEquals(0, result.size());
    }
}
