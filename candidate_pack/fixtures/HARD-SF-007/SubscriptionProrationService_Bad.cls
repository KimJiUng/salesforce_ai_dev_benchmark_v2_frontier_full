public class SubscriptionProrationService_Bad {
    public static List<Invoice_Line__c> createLines(List<Subscription__c> subs, Date periodStart, Date periodEnd) {
        List<Invoice_Line__c> lines = new List<Invoice_Line__c>();
        for (Subscription__c s : subs) {
            Integer days = periodStart.daysBetween(periodEnd);
            Decimal amount = (s.Monthly_Price__c / 30) * days;
            lines.add(new Invoice_Line__c(
                Subscription__c = s.Id,
                Amount__c = amount.setScale(2),
                CurrencyIsoCode = UserInfo.getDefaultCurrency()
            ));
        }
        insert lines;
        return lines;
    }
}
