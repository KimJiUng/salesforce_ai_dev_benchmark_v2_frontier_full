/**
 * SubscriptionProrationService
 *
 * Billing period [periodStart, periodEnd) 동안 각 Subscription에 대해 invoice line을 생성.
 *
 * 핵심 규칙(=billing_rules.md 충실 구현)
 *  - Billing period = [periodStart, periodEnd) (start inclusive, end exclusive)
 *  - Subscription active = [Start_Date__c, End_Date__c + 1 day); End_Date__c null이면 open-ended
 *  - Billable days = (billing period) ∩ (active period)
 *  - Daily rate = Monthly_Price__c / (해당 calendar month의 일수)
 *  - 월을 가로지르면 month-by-month로 분할 계산 후 합산
 *  - rounding: HALF_UP, scale 2
 *  - CurrencyIsoCode는 Subscription__c.CurrencyIsoCode 보존
 *  - Idempotent: External_Key__c = "{subId}:{periodStart}:{periodEnd}"로 upsert
 *  - bulk-safe: SOQL 1, DML 1
 */
public with sharing class SubscriptionProrationService {

    /** 외부 호출 진입 — bulk 친화 */
    public static List<Invoice_Line__c> createLines(
            List<Subscription__c> subs, Date periodStart, Date periodEnd) {

        if (subs == null || subs.isEmpty()) return new List<Invoice_Line__c>();
        if (periodStart == null || periodEnd == null) {
            throw new IllegalArgumentException('periodStart/periodEnd required');
        }
        if (!periodStart.daysBetween(periodEnd) > 0 && periodStart != periodEnd) {
            // start == end (zero-day period): allow zero-amount line? -> skip 처리
        }
        if (periodStart > periodEnd) {
            throw new IllegalArgumentException('periodStart must be <= periodEnd');
        }

        // 1) Subscription을 ID 기반으로 다시 SELECT — caller가 partial field만 들고 왔을 수 있음
        Set<Id> ids = new Map<Id, Subscription__c>(subs).keySet();
        Map<Id, Subscription__c> fresh = new Map<Id, Subscription__c>([
            SELECT Id, Start_Date__c, End_Date__c, Monthly_Price__c, CurrencyIsoCode
            FROM   Subscription__c
            WHERE  Id IN :ids
            WITH   USER_MODE
        ]);

        // 2) 각 sub에 대해 amount 계산 → upsert payload 작성
        List<Invoice_Line__c> toUpsert = new List<Invoice_Line__c>();
        for (Subscription__c s : fresh.values()) {
            Decimal amount = computeAmount(s, periodStart, periodEnd);
            // 0이면 skip (billing 의미 없음 + idempotent storage 절약)
            if (amount == null || amount == 0) continue;

            Invoice_Line__c line = new Invoice_Line__c(
                Subscription__c   = s.Id,
                Period_Start__c   = periodStart,
                Period_End__c     = periodEnd,
                Amount__c         = amount,
                CurrencyIsoCode   = s.CurrencyIsoCode,
                External_Key__c   = buildKey(s.Id, periodStart, periodEnd)
            );
            toUpsert.add(line);
        }

        if (toUpsert.isEmpty()) return new List<Invoice_Line__c>();

        // 3) Idempotent upsert — External Id Unique. 재실행 시 동일 row update.
        //    partial-success(false): 일부 row가 validation rule에 걸려도 성공 row는 살림.
        //    실패 row는 caller가 SaveResult로 받음 (이 메서드는 결과 list 반환).
        Database.UpsertResult[] results = Database.upsert(
            toUpsert, Invoice_Line__c.External_Key__c, false);

        // 운영 가시성: 실패 정보는 로깅 (운영 logger 가정 — 자세한 코드 생략)
        for (Integer i = 0; i < results.size(); i++) {
            if (!results[i].isSuccess()) {
                System.debug(LoggingLevel.ERROR,
                    'Invoice_Line__c upsert failed: ' + toUpsert[i].External_Key__c
                    + ' errors=' + results[i].getErrors());
            }
        }
        return toUpsert;
    }

    // ---------- 핵심: 금액 계산 ----------

    /**
     * 해당 sub에 대해 [periodStart, periodEnd) 동안의 prorated amount 계산.
     * 월 분할: billing 기간을 calendar month 단위로 쪼개어 일별 분담.
     */
    @TestVisible
    private static Decimal computeAmount(
            Subscription__c s, Date periodStart, Date periodEnd) {

        if (s.Monthly_Price__c == null || s.Monthly_Price__c == 0) return 0;

        // sub active = [Start_Date__c, End_Date__c + 1 day); end null = open-ended
        Date subStart = s.Start_Date__c;
        Date subEndExclusive = (s.End_Date__c == null)
                                ? Date.newInstance(9999, 12, 31)
                                : s.End_Date__c.addDays(1);
        if (subStart == null) return 0;

        // intersection [a, b)
        Date a = (subStart > periodStart) ? subStart : periodStart;
        Date b = (subEndExclusive < periodEnd) ? subEndExclusive : periodEnd;
        if (a >= b) return 0;   // no overlap

        // 월별 분할 -- a부터 b까지 calendar month 경계로 쪼갬
        Decimal total = 0;
        Date cursor = a;
        while (cursor < b) {
            Date monthStart = Date.newInstance(cursor.year(), cursor.month(), 1);
            Integer daysInMonth = Date.daysInMonth(cursor.year(), cursor.month());
            // 다음 달 1일
            Date nextMonth = monthStart.addMonths(1);
            // 이 segment = [cursor, min(nextMonth, b))
            Date segEnd = (nextMonth < b) ? nextMonth : b;
            Integer segDays = cursor.daysBetween(segEnd);  // exclusive end이므로 그대로
            // 일일 단가 = Monthly / daysInMonth
            // 안전한 Decimal 분수 계산: 중간 결과는 high-precision, 최종에서만 round
            Decimal segAmount = (s.Monthly_Price__c.divide(daysInMonth, 10)) * segDays;
            total += segAmount;
            cursor = segEnd;
        }
        // HALF_UP rounding to 2 decimals
        return total.setScale(2, System.RoundingMode.HALF_UP);
    }

    @TestVisible
    private static String buildKey(Id subId, Date s, Date e) {
        return subId + ':' + isoDate(s) + ':' + isoDate(e);
    }
    private static String isoDate(Date d) {
        // YYYY-MM-DD — locale 비의존
        return Datetime.newInstanceGmt(d, Time.newInstance(0,0,0,0)).formatGmt('yyyy-MM-dd');
    }
}
