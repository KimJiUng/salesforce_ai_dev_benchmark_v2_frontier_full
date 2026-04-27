Proration rules:
- Billing period is [periodStart, periodEnd), inclusive start and exclusive end.
- Subscription active period is [Start_Date__c, End_Date__c + 1 day). If End_Date__c is null, it is open-ended.
- Billable days are the intersection of billing period and active period.
- Daily rate for a date is Monthly_Price__c divided by the number of days in that date's calendar month.
- If a billing period spans months, split calculation by calendar month and sum.
- Round final Amount__c half-up to 2 decimal places.
- Preserve Subscription__c.CurrencyIsoCode.
- Do not create duplicate invoice lines for the same Subscription__c + Period_Start__c + Period_End__c if rerun.
- Use `Database.insert/update` with partial success if appropriate, but explain the choice.

Examples:
- Monthly price 310.00 USD, active Jan 1-Jan 31, period Jan 1-Feb 1 => 310.00.
- Monthly price 310.00 USD, active Jan 16-Jan 31, period Jan 1-Feb 1 => 160.00 because 16 active days / 31 * 310.
- Monthly price 300.00 USD, active Feb 1-Feb 29 in leap year 2024, period Feb 1-Mar 1 => 300.00.
- Monthly price 300.00 USD, active Feb 15-Feb 29 in 2024, period Feb 1-Mar 1 => 155.17 because 15 / 29 * 300.
