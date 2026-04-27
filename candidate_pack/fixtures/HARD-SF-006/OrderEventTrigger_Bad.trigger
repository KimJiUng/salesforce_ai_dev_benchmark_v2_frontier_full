trigger OrderEventTrigger_Bad on Order_Event__e (after insert) {
    for (Order_Event__e evt : Trigger.New) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint('callout:Fulfillment/orders');
        req.setMethod('POST');
        req.setBody(evt.Payload__c);
        HttpResponse res = new Http().send(req);
        if (res.getStatusCode() >= 300) {
            throw new EventBus.RetryableException('Failed: ' + res.getStatus());
        }
    }
}
