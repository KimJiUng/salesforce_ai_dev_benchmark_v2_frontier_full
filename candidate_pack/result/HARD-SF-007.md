# HARD-SF-007 - Subscription Proration, Multi-Currency, Idempotency

## 1. Revised service code

```apex
public with sharing class SubscriptionProrationService {
    public static List<Invoice_Line__c> createLines(
        List<Subscription__c> subscriptions,
        Date periodStart,
        Date periodEnd
    ) {
        if (subscriptions == null || subscriptions.isEmpty()) {
            return new List<Invoice_Line__c>();
        }
        if (periodStart == null || periodEnd == null || periodStart >= periodEnd) {
            throw new IllegalArgumentException('A valid [periodStart, periodEnd) range is required.');
        }

        Map<String, Invoice_Line__c> linesByKey = new Map<String, Invoice_Line__c>();
        for (Subscription__c sub : subscriptions) {
            if (sub.Id == null ||
                sub.Start_Date__c == null ||
                sub.Monthly_Price__c == null) {
                continue;
            }

            Date activeStart = maxDate(periodStart, sub.Start_Date__c);
            Date activeEndExclusive = sub.End_Date__c == null
                ? periodEnd
                : minDate(periodEnd, sub.End_Date__c.addDays(1));

            if (activeStart >= activeEndExclusive) {
                continue;
            }

            Decimal amount = calculateAmount(
                sub.Monthly_Price__c,
                activeStart,
                activeEndExclusive
            );

            String externalKey = sub.Id + ':' + String.valueOf(periodStart) + ':' + String.valueOf(periodEnd);
            linesByKey.put(externalKey, new Invoice_Line__c(
                Subscription__c = sub.Id,
                Period_Start__c = periodStart,
                Period_End__c = periodEnd,
                Amount__c = amount,
                CurrencyIsoCode = sub.CurrencyIsoCode,
                External_Key__c = externalKey
            ));
        }

        if (linesByKey.isEmpty()) {
            return new List<Invoice_Line__c>();
        }

        List<Invoice_Line__c> lines = linesByKey.values();
        Database.UpsertResult[] results =
            Database.upsert(lines, Invoice_Line__c.External_Key__c, false);

        List<Invoice_Line__c> successful = new List<Invoice_Line__c>();
        for (Integer i = 0; i < results.size(); i++) {
            if (results[i].isSuccess()) {
                lines[i].Id = results[i].getId();
                successful.add(lines[i]);
            }
        }
        return successful;
    }

    private static Decimal calculateAmount(Decimal monthlyPrice, Date startInclusive, Date endExclusive) {
        Decimal total = 0;
        Date cursor = startInclusive;

        while (cursor < endExclusive) {
            Integer daysInMonth = Date.daysInMonth(cursor.year(), cursor.month());
            Date nextMonth = Date.newInstance(cursor.year(), cursor.month(), daysInMonth).addDays(1);
            Date segmentEnd = minDate(endExclusive, nextMonth);
            Integer billableDays = cursor.daysBetween(segmentEnd);

            total += (monthlyPrice / daysInMonth) * billableDays;
            cursor = segmentEnd;
        }

        return total.setScale(2, RoundingMode.HALF_UP);
    }

    private static Date minDate(Date a, Date b) {
        return a.daysBetween(b) >= 0 ? a : b;
    }

    private static Date maxDate(Date a, Date b) {
        return a.daysBetween(b) >= 0 ? b : a;
    }
}
```

## 2. Test class

```apex
@IsTest
private class SubscriptionProrationServiceTest {
    @IsTest
    static void fullJanuaryBillsFullAmount() {
        Subscription__c sub = insertSub(Date.newInstance(2026, 1, 1), Date.newInstance(2026, 1, 31), 310, 'USD');

        List<Invoice_Line__c> lines = SubscriptionProrationService.createLines(
            new List<Subscription__c>{ sub },
            Date.newInstance(2026, 1, 1),
            Date.newInstance(2026, 2, 1)
        );

        System.assertEquals(1, lines.size());
        System.assertEquals(310.00, lines[0].Amount__c);
        System.assertEquals('USD', lines[0].CurrencyIsoCode);
    }

    @IsTest
    static void partialJanuaryUsesActualDays() {
        Subscription__c sub = insertSub(Date.newInstance(2026, 1, 16), Date.newInstance(2026, 1, 31), 310, 'USD');

        List<Invoice_Line__c> lines = SubscriptionProrationService.createLines(
            new List<Subscription__c>{ sub },
            Date.newInstance(2026, 1, 1),
            Date.newInstance(2026, 2, 1)
        );

        System.assertEquals(160.00, lines[0].Amount__c);
    }

    @IsTest
    static void leapYearFebruaryPartial() {
        Subscription__c sub = insertSub(Date.newInstance(2024, 2, 15), Date.newInstance(2024, 2, 29), 300, 'USD');

        List<Invoice_Line__c> lines = SubscriptionProrationService.createLines(
            new List<Subscription__c>{ sub },
            Date.newInstance(2024, 2, 1),
            Date.newInstance(2024, 3, 1)
        );

        System.assertEquals(155.17, lines[0].Amount__c);
    }

    @IsTest
    static void openEndedAndMultiCurrencyArePreserved() {
        Subscription__c sub = insertSub(Date.newInstance(2026, 4, 1), null, 300, 'EUR');

        List<Invoice_Line__c> lines = SubscriptionProrationService.createLines(
            new List<Subscription__c>{ sub },
            Date.newInstance(2026, 4, 1),
            Date.newInstance(2026, 5, 1)
        );

        System.assertEquals(300.00, lines[0].Amount__c);
        System.assertEquals('EUR', lines[0].CurrencyIsoCode);
    }

    @IsTest
    static void noOverlapCreatesNoLine() {
        Subscription__c sub = insertSub(Date.newInstance(2026, 6, 1), Date.newInstance(2026, 6, 30), 300, 'USD');

        List<Invoice_Line__c> lines = SubscriptionProrationService.createLines(
            new List<Subscription__c>{ sub },
            Date.newInstance(2026, 5, 1),
            Date.newInstance(2026, 6, 1)
        );

        System.assertEquals(0, lines.size());
    }

    @IsTest
    static void rerunIsIdempotent() {
        Subscription__c sub = insertSub(Date.newInstance(2026, 1, 1), Date.newInstance(2026, 1, 31), 310, 'USD');
        Date startDate = Date.newInstance(2026, 1, 1);
        Date endDate = Date.newInstance(2026, 2, 1);

        SubscriptionProrationService.createLines(new List<Subscription__c>{ sub }, startDate, endDate);
        SubscriptionProrationService.createLines(new List<Subscription__c>{ sub }, startDate, endDate);

        System.assertEquals(1, [
            SELECT count()
            FROM Invoice_Line__c
            WHERE Subscription__c = :sub.Id
            AND Period_Start__c = :startDate
            AND Period_End__c = :endDate
        ]);
    }

    private static Subscription__c insertSub(Date startDate, Date endDate, Decimal price, String isoCode) {
        Subscription__c sub = new Subscription__c(
            Name = 'Test Subscription',
            Start_Date__c = startDate,
            End_Date__c = endDate,
            Monthly_Price__c = price,
            CurrencyIsoCode = isoCode
        );
        insert sub;
        return sub;
    }
}
```

## 3. Date, rounding, and idempotency explanation

- Billing period is `[periodStart, periodEnd)`.
- Subscription End Date is inclusive, so the service converts it to exclusive by adding one day.
- Spanning months are split by calendar month, and each segment uses that month day count.
- Final amount uses `RoundingMode.HALF_UP` to two decimals.
- `CurrencyIsoCode` is copied from Subscription.
- `External_Key__c = SubscriptionId:periodStart:periodEnd` prevents duplicate invoice lines on rerun.
- Partial `Database.upsert(..., false)` allows one bad line to fail without blocking other subscriptions.

## 4. Metadata improvement suggestions

- Add a unique external id on `Invoice_Line__c.External_Key__c`.
- Add a validation rule requiring `Period_Start__c < Period_End__c`.
- Add indexes on `Subscription__c`, `Period_Start__c`, and `Period_End__c` for invoice lookups.
- Store billing rules in custom metadata if products need different proration models.
