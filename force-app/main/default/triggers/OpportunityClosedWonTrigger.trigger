trigger OpportunityClosedWonTrigger on Opportunity_Closed_Won__e (after insert) {
    System.debug('=== OPPORTUNITY CLOSED WON TRIGGER FIRED ===');
    System.debug('Number of events: ' + Trigger.new.size());
    
    // Process each event asynchronously
    for (Opportunity_Closed_Won__e event : Trigger.new) {
        System.debug('Processing event for Opportunity ID: ' + event.Opportunity_Id__c);
        // Enqueue the processing job
        System.enqueueJob(new OpportunityClosedWonProcessor(event.Opportunity_Id__c));
        System.debug('Successfully enqueued OpportunityClosedWonProcessor');
    }
    
    System.debug('=== OPPORTUNITY CLOSED WON TRIGGER COMPLETE ===');
}
