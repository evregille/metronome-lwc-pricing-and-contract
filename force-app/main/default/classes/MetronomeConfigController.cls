public with sharing class MetronomeConfigController {
    
    private static final String DEFAULT_API_BASE_URL = 'https://api.metronome.com/v1';
    private static final String CONFIG_NAME = 'Default';
    
    /**
     * Get the current Metronome API configuration
     */
    @AuraEnabled
    public static MetronomeConfig getConfig() {
        try {
            List<Metronome_Config__c> configs = [SELECT Id, API_Token__c, API_Base_URL__c, Default_Rate_Card_ID__c, Commit_Product_ID__c 
                                                FROM Metronome_Config__c 
                                                LIMIT 1];
            
            if (configs.isEmpty()) {
                // Return default configuration if none exists
                return new MetronomeConfig(
                    '', // Empty API token
                    DEFAULT_API_BASE_URL,
                    '', // Empty default rate card ID
                    ''  // Empty commit product ID
                );
            }
            
            Metronome_Config__c config = configs[0];
            return new MetronomeConfig(
                config.API_Token__c,
                config.API_Base_URL__c != null ? config.API_Base_URL__c : DEFAULT_API_BASE_URL,
                config.Default_Rate_Card_ID__c,
                config.Commit_Product_ID__c
            );
        } catch (Exception e) {
            throw new AuraHandledException('Error retrieving configuration: ' + e.getMessage());
        }
    }
    
    /**
     * Save the Metronome API configuration
     */
    @AuraEnabled
    public static String saveConfig(String apiToken, String apiBaseUrl, String defaultRateCardId, String commitProductId) {
        try {
            // Allow empty API token to clear configuration
            
            if (String.isBlank(apiBaseUrl)) {
                apiBaseUrl = DEFAULT_API_BASE_URL;
            }
            
            // Get or create the configuration record
            List<Metronome_Config__c> configs = [SELECT Id, API_Token__c, API_Base_URL__c, Default_Rate_Card_ID__c, Commit_Product_ID__c 
                                                FROM Metronome_Config__c 
                                                LIMIT 1];
            
            Metronome_Config__c config;
            if (configs.isEmpty()) {
                config = new Metronome_Config__c();
            } else {
                config = configs[0];
            }
            
            // Update the configuration
            config.API_Token__c = apiToken;
            config.API_Base_URL__c = apiBaseUrl;
            config.Default_Rate_Card_ID__c = defaultRateCardId;
            config.Commit_Product_ID__c = commitProductId;
            
            // Save the configuration
            upsert config;
            
            return 'Configuration saved successfully';
        } catch (Exception e) {
            throw new AuraHandledException('Error saving configuration: ' + e.getMessage());
        }
    }
    
    /**
     * Clear the Metronome API configuration
     */
    @AuraEnabled
    public static String clearConfig() {
        try {
            // Get existing configuration records
            List<Metronome_Config__c> configs = [SELECT Id FROM Metronome_Config__c LIMIT 1];
            
            if (!configs.isEmpty()) {
                // Delete the existing configuration
                delete configs[0];
            }
            
            return 'Configuration cleared successfully';
        } catch (Exception e) {
            throw new AuraHandledException('Error clearing configuration: ' + e.getMessage());
        }
    }
    
    /**
     * Test the API configuration by making a simple API call
     */
    @AuraEnabled
    public static String testConfig(String apiToken, String apiBaseUrl) {
        try {
            if (String.isBlank(apiToken)) {
                throw new AuraHandledException('API Token is required for testing');
            }
            
            if (String.isBlank(apiBaseUrl)) {
                apiBaseUrl = DEFAULT_API_BASE_URL;
            }
            
            // Create HTTP request to test the API
            HttpRequest req = new HttpRequest();
            req.setEndpoint(apiBaseUrl + '/contract-pricing/rate-cards/list');
            req.setMethod('POST');
            req.setHeader('Authorization', 'Bearer ' + apiToken);
            req.setHeader('Content-Type', 'application/json');
            req.setBody('{}');
            req.setTimeout(30000); // 30 second timeout
            
            // Send the request
            Http http = new Http();
            HttpResponse res = http.send(req);
            
            if (res.getStatusCode() == 200) {
                return 'API connection successful! Status: ' + res.getStatusCode();
            } else {
                return 'API connection failed. Status: ' + res.getStatusCode() + ' - ' + res.getBody();
            }
        } catch (Exception e) {
            throw new AuraHandledException('Error testing API configuration: ' + e.getMessage());
        }
    }
    
    /**
     * Wrapper class for configuration data
     */
    public class MetronomeConfig {
        @AuraEnabled public String apiToken;
        @AuraEnabled public String apiBaseUrl;
        @AuraEnabled public String defaultRateCardId;
        @AuraEnabled public String commitProductId;
        
        public MetronomeConfig(String apiToken, String apiBaseUrl, String defaultRateCardId, String commitProductId) {
            this.apiToken = apiToken;
            this.apiBaseUrl = apiBaseUrl;
            this.defaultRateCardId = defaultRateCardId;
            this.commitProductId = commitProductId;
        }
    }
}
