global class OpenPipelineRollupBatch_Bad implements Database.Batchable<SObject>, Schedulable {
    global void execute(SchedulableContext sc) {
        Database.executeBatch(new OpenPipelineRollupBatch_Bad(), 200);
    }

    global Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator([
            SELECT Id, Open_Pipeline__c,
                (SELECT Id, Amount, StageName, IsClosed FROM Opportunities WHERE IsClosed = false)
            FROM Account
        ]);
    }

    global void execute(Database.BatchableContext bc, List<Account> scope) {
        for (Account a : scope) {
            Decimal total = 0;
            for (Opportunity o : a.Opportunities) {
                total += o.Amount == null ? 0 : o.Amount;
            }
            a.Open_Pipeline__c = total;
            update a;
        }
    }

    global void finish(Database.BatchableContext bc) {}
}
