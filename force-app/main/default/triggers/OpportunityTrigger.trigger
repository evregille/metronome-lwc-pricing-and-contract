trigger OpportunityTrigger on Opportunity (after update) {
    // Check if any opportunity was closed won
    List<Opportunity_Closed_Won__e> events = new List<Opportunity_Closed_Won__e>();
    
    for (Opportunity opp : Trigger.new) {
        Opportunity oldOpp = Trigger.oldMap.get(opp.Id);
        
        // Check if opportunity was just closed won
        if (opp.StageName == 'Closed Won' && oldOpp.StageName != 'Closed Won') {
            Opportunity_Closed_Won__e event = new Opportunity_Closed_Won__e();
            event.Opportunity_Id__c = opp.Id;
            events.add(event);
        }
    }
    
    // Publish events if any were created
    if (!events.isEmpty()) {
        List<Database.SaveResult> results = EventBus.publish(events);
        
        // Log any errors
        for (Database.SaveResult result : results) {
            if (!result.isSuccess()) {
                System.debug('Error publishing Opportunity Closed Won event: ' + result.getErrors());
            }
        }
    }
}
