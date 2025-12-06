public class OpportunityClosedWonProcessor implements Queueable, Database.AllowsCallouts {
    
    private String opportunityId;
    private String accountId;
    
    public OpportunityClosedWonProcessor(String opportunityId) {
        this.opportunityId = opportunityId;
    }
    
    public void execute(QueueableContext context) {
        try {
            
            // Step 1: Collect all opportunity data
            OpportunityDataCollector.OpportunityData oppData = OpportunityDataCollector.collectOpportunityData(opportunityId);
            this.accountId = oppData.accountId; // Store account ID for later use
            
            // Step 2: Provision to Metronome
            MetronomeProvisioner.ProvisioningResponse response = MetronomeProvisioner.provisionOpportunityToMetronome(oppData);
            
            // Step 3: Log the result
            if (response.success) {
                
                // Update Account record with Metronome contract ID
                updateAccountWithMetronomeData(response);
                
            } else {
                
                // TODO: Create error log record or send notification
                logProvisioningError(response);
            }
            
            
        } catch (Exception e) {
            
            // TODO: Create error log record
            logProcessingError(e);
        }
    }
    
    private void updateAccountWithMetronomeData(MetronomeProvisioner.ProvisioningResponse response) {
        try {
            // Update the Account with Metronome contract ID if available
            if (String.isNotBlank(response.metronomeContractId) && String.isNotBlank(this.accountId)) {
                Account account = new Account(Id = this.accountId);
                account.Metronome_Contract_ID__c = response.metronomeContractId;
                update account;
            }
            
        } catch (Exception e) {
            // Log error but don't throw - provisioning was successful, just the update failed
        }
    }
    
    private void logProvisioningError(MetronomeProvisioner.ProvisioningResponse response) {
        try {
            // TODO: Create a custom object to log provisioning errors
            // For now, just logging to debug
            
            
            // Example of creating an error log record:
            /*
            Provisioning_Error_Log__c errorLog = new Provisioning_Error_Log__c();
            errorLog.Opportunity_Id__c = opportunityId;
            errorLog.Error_Type__c = 'Metronome Provisioning';
            errorLog.Error_Message__c = result.message;
            errorLog.Error_Details__c = String.join(result.errors, '; ');
            errorLog.Error_Date__c = System.now();
            
            insert errorLog;
            */
            
        } catch (Exception e) {
        }
    }
    
    private void logProcessingError(Exception e) {
        try {
            // TODO: Create a custom object to log processing errors
            // For now, just logging to debug
            
            
            // Example of creating an error log record:
            /*
            Provisioning_Error_Log__c errorLog = new Provisioning_Error_Log__c();
            errorLog.Opportunity_Id__c = opportunityId;
            errorLog.Error_Type__c = 'Processing Error';
            errorLog.Error_Message__c = e.getMessage();
            errorLog.Error_Details__c = e.getStackTraceString();
            errorLog.Error_Date__c = System.now();
            
            insert errorLog;
            */
            
        } catch (Exception logError) {
        }
    }
}
