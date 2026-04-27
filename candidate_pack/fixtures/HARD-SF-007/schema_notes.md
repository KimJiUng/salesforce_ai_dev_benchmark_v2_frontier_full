Assumed metadata:
- Subscription__c.Start_Date__c: Date
- Subscription__c.End_Date__c: Date, nullable
- Subscription__c.Monthly_Price__c: Currency(18,2)
- Subscription__c.CurrencyIsoCode enabled in org
- Invoice_Line__c.Subscription__c: Lookup(Subscription__c)
- Invoice_Line__c.Period_Start__c, Period_End__c: Date
- Invoice_Line__c.Amount__c: Currency(18,2)
- Invoice_Line__c.External_Key__c: Text, Unique, External ID; expected format SubscriptionId:periodStart:periodEnd
