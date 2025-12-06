public class MetronomeProvisioner {
    
    private static final String CONFIG_NAME = 'Default';
    private static final String DEFAULT_API_BASE_URL = 'https://api.metronome.com/v1';
    
    /**
     * Get API configuration from Custom Setting
     */
    private static Metronome_Config__c getApiConfig() {
        List<Metronome_Config__c> configs = [SELECT Id, API_Token__c, API_Base_URL__c, Commit_Product_ID__c 
                                            FROM Metronome_Config__c 
                                            LIMIT 1];
        if (configs.isEmpty()) {
            throw new CalloutException('Metronome API configuration not found. Please configure the API settings first.');
        }
        Metronome_Config__c config = configs[0];
        if (String.isBlank(config.API_Token__c)) {
            throw new CalloutException('Metronome API Token is not configured. Please set up the API configuration first.');
        }
        return config;
    }
    
    /**
     * Get API Token from configuration
     */
    private static String getApiToken() {
        return getApiConfig().API_Token__c;
    }
    
    /**
     * Get API Base URL from configuration
     */
    private static String getApiBaseUrl() {
        Metronome_Config__c config = getApiConfig();
        return String.isNotBlank(config.API_Base_URL__c) ? config.API_Base_URL__c : DEFAULT_API_BASE_URL;
    }
    
    public class ProvisioningRequest {
        public String opportunityId;
        public String accountName;
        public String accountId;
        public String metronomeCustomerId;
        public String billingProviderName;
        public String billingProviderCustomerId;
        public String opportunityName;
        public String contractType;
        public String contractStartDate;
        public String contractEndDate;
        public Decimal globalDiscount;
        public List<String> discountProductIds;
        public Boolean isDiscountCommitSpecific;
        public String internalCustomerId;
        public List<ProductInfo> products;
        public List<CommitScheduleInfo> commitAccessSchedules;
        
        // Price Book Information
        public String pricebookId;
        public String pricebookName;
        public String metronomeRateCardAlias;
    }
    
    public class ProductInfo {
        public String productId;
        public String metronomeProductId;
        public String productName;
        public String productFamily;
        public String pricebookId;
        public String pricebookName;
        public Decimal unitPrice;
        public Decimal quantity;
        public Decimal totalPrice;
        public Decimal discount;
        public String pricingGroupValues;
    }
    
    public class CommitScheduleInfo {
        public String scheduleId;
        public String scheduleName;
        public String startDate;
        public String endDate;
        public Decimal commitAmount;
        public String frequency;
        public String applicableProducts;
    }
    
    public class ProvisioningResponse {
        public Boolean success;
        public String message;
        public String metronomeCustomerId;
        public String metronomeContractId;
        public List<String> errors;
    }
    
    public static ProvisioningResponse provisionOpportunityToMetronome(OpportunityDataCollector.OpportunityData oppData) {
        
        ProvisioningResponse response = new ProvisioningResponse();
        response.success = false;
        response.errors = new List<String>();
        
        try {
            // Validate API configuration first
            try {
                Metronome_Config__c apiConfig = getApiConfig();
            } catch (Exception e) {
                response.errors.add('API configuration error: ' + e.getMessage());
                response.message = 'API configuration error: ' + e.getMessage();
                return response;
            }
            
            // Validate input data
            List<String> validationErrors = OpportunityDataCollector.validateOpportunityData(oppData);
            if (!validationErrors.isEmpty()) {
                response.errors.addAll(validationErrors);
                response.message = 'Validation failed: ' + String.join(validationErrors, ', ');
                return response;
            }
            
            // Convert OpportunityData to ProvisioningRequest
            ProvisioningRequest request = convertToProvisioningRequest(oppData);
            
            // Step 4: Create or update customer in Metronome
            String metronomeCustomerId = createOrUpdateCustomer(request);
            if (String.isBlank(metronomeCustomerId)) {
                response.errors.add('Failed to create/update customer in Metronome');
                response.message = 'Customer provisioning failed';
                return response;
            }
            
            // Step 5: Create contract in Metronome (BEFORE any DML operations)
            String metronomeContractId = createContract(request, metronomeCustomerId);
            if (String.isBlank(metronomeContractId)) {
                response.errors.add('Failed to create contract in Metronome');
                response.message = 'Contract provisioning failed';
                response.success = false;
                // Note: We still need to update the Account with the Customer ID even if contract failed
            } else {
                response.success = true;
                response.message = 'Opportunity successfully provisioned to Metronome';
                response.metronomeContractId = metronomeContractId;
            }
            
            // Step 6: Update Salesforce Account with Metronome Customer ID (ALWAYS, regardless of contract success/failure)
            Boolean accountUpdated = updateSalesforceAccountWithMetronomeId(request.accountId, metronomeCustomerId);
            if (!accountUpdated) {
                // Note: We continue with the process as the customer was created successfully in Metronome
            } else {
            }
            
            // Always set the customer ID in the response
            response.metronomeCustomerId = metronomeCustomerId;
            
            
        } catch (Exception e) {
            response.errors.add('Unexpected error: ' + e.getMessage());
            response.message = 'Provisioning failed with unexpected error';
        }
        
        return response;
    }
    
    private static ProvisioningRequest convertToProvisioningRequest(OpportunityDataCollector.OpportunityData oppData) {
        ProvisioningRequest request = new ProvisioningRequest();
        
        request.opportunityId = oppData.opportunityId; // Using actual opportunity ID
        request.accountName = oppData.accountName;
        request.accountId = oppData.accountId;
        request.metronomeCustomerId = oppData.metronomeCustomerId;
        request.billingProviderName = oppData.billingProviderName;
        request.internalCustomerId = oppData.internalCustomerId;
        request.billingProviderCustomerId = oppData.billingProviderCustomerId;
        request.opportunityName = oppData.opportunityName;
        request.contractType = oppData.contractType;
        request.contractStartDate = oppData.contractStartDate != null ? oppData.contractStartDate.format() : null;
        request.contractEndDate = oppData.contractEndDate != null ? oppData.contractEndDate.format() : null;
        request.globalDiscount = oppData.globalDiscount;
        request.discountProductIds = oppData.discountProductIds;
        request.isDiscountCommitSpecific = oppData.isDiscountCommitSpecific;
        
        // Convert products (using data already collected - matching Workato approach)
        request.products = new List<ProductInfo>();
        for (OpportunityDataCollector.OpportunityLineItemData product : oppData.products) {
            ProductInfo productInfo = new ProductInfo();
            productInfo.productId = product.productId;
            productInfo.productName = product.productName;
            productInfo.metronomeProductId = product.metronomeProductId;
            productInfo.productFamily = product.productFamily;
            productInfo.pricingGroupValues = product.pricingGroupValues;
            productInfo.pricebookId = product.pricebookId;
            productInfo.pricebookName = product.pricebookName;
            productInfo.unitPrice = product.unitPrice;
            productInfo.quantity = product.quantity;
            productInfo.totalPrice = product.totalPrice;
            productInfo.discount = product.discount;
            
            // Log product information for debugging
            
            // Note: We no longer need additional queries since we collect all data upfront
            
            request.products.add(productInfo);
        }
        
        // Convert commit access schedules
        request.commitAccessSchedules = new List<CommitScheduleInfo>();
        for (OpportunityDataCollector.CommitAccessScheduleData schedule : oppData.commitAccessSchedules) {
            CommitScheduleInfo scheduleInfo = new CommitScheduleInfo();
            scheduleInfo.scheduleId = schedule.scheduleId;
            scheduleInfo.scheduleName = schedule.scheduleName;
            scheduleInfo.startDate = schedule.startDate != null ? schedule.startDate.format() : null;
            scheduleInfo.endDate = schedule.endDate != null ? schedule.endDate.format() : null;
            scheduleInfo.commitAmount = schedule.commitAmount;
            scheduleInfo.frequency = schedule.frequency;
            scheduleInfo.applicableProducts = schedule.applicableProducts;
            request.commitAccessSchedules.add(scheduleInfo);
        }
        
        // Convert price book information
        request.pricebookId = oppData.pricebookId;
        request.pricebookName = oppData.pricebookName;
        request.metronomeRateCardAlias = oppData.metronomeRateCardAlias;
        
        return request;
    }
    
    private static String createOrUpdateCustomer(ProvisioningRequest request) {
        
        // Check if Metronome customer ID already exists in Salesforce Account
        String existingMetronomeCustomerId = getMetronomeCustomerIdFromAccount(request.accountId);
        
        // If Metronome customer ID already exists in Salesforce, return it
        if (String.isNotBlank(existingMetronomeCustomerId)) {
            return existingMetronomeCustomerId;
        }
        
        // Step 1: Create new customer in Metronome (or get existing if conflict)
        String metronomeCustomerId = createCustomer(request);
        if (String.isBlank(metronomeCustomerId)) {
            return null;
        }
        
        // Step 2: Update customer config with Salesforce Account ID
        Boolean configUpdated = updateCustomerConfig(metronomeCustomerId, request.accountId);
        if (!configUpdated) {
            // Note: We still return the customer ID as the customer was created/found successfully
        }
        
        // Note: Salesforce Account update is handled in the main provisioning method after all callouts
        
        return metronomeCustomerId;
    }
    
    private static String getMetronomeCustomerIdFromAccount(String accountId) {
        try {
            // Query the Account to get the Metronome Customer ID
            List<Account> accounts = [
                SELECT Id, Metronome_Customer_ID__c 
                FROM Account 
                WHERE Id = :accountId 
                LIMIT 1
            ];
            
            if (!accounts.isEmpty()) {
                String metronomeCustomerId = accounts[0].Metronome_Customer_ID__c;
                return metronomeCustomerId;
            } else {
                return null;
            }
            
        } catch (Exception e) {
            return null;
        }
    }
    
    private static String createCustomer(ProvisioningRequest request) {
        
        try {
            HttpRequest httpRequest = new HttpRequest();
            httpRequest.setEndpoint(getApiBaseUrl() + '/customers');
            httpRequest.setMethod('POST');
            httpRequest.setHeader('Authorization', 'Bearer ' + getApiToken());
            httpRequest.setHeader('Content-Type', 'application/json');
            httpRequest.setTimeout(30000); // 30 second timeout
            
            // Prepare customer data
            Map<String, Object> customerData = new Map<String, Object>();
            customerData.put('name', request.accountName);
            
            // Add ingest aliases if we have an internal customer ID
            if (String.isNotBlank(request.internalCustomerId)) {
                List<String> ingestAliases = new List<String>();
                ingestAliases.add(request.internalCustomerId);
                customerData.put('ingest_aliases', ingestAliases);
            }
            
            // Add custom_fields for NetSuite if billing provider is NetSuite and customer ID exists
            if (String.isNotBlank(request.billingProviderName) && 
                request.billingProviderName.equalsIgnoreCase('netsuite') && 
                String.isNotBlank(request.billingProviderCustomerId)) {
                Map<String, Object> customFields = new Map<String, Object>();
                customFields.put('netsuite_customer_id', request.billingProviderCustomerId);
                customerData.put('custom_fields', customFields);
            }
            
            httpRequest.setBody(JSON.serialize(customerData));
            
            
            Http http = new Http();
            HttpResponse response = http.send(httpRequest);
            
            
            if (response.getStatusCode() == 200 || response.getStatusCode() == 201) {
                Map<String, Object> responseData = (Map<String, Object>) JSON.deserializeUntyped(response.getBody());
                Map<String, Object> data = (Map<String, Object>) responseData.get('data');
                String customerId = (String) data.get('id');
                return customerId;
            } else if (response.getStatusCode() == 409) {
                // Customer already exists - extract the existing customer ID
                Map<String, Object> responseData = (Map<String, Object>) JSON.deserializeUntyped(response.getBody());
                String existingCustomerId = (String) responseData.get('conflicting_id');
                return existingCustomerId;
            } else {
                return null;
            }
            
        } catch (Exception e) {
            return null;
        }
    }
    
    private static Boolean updateCustomerConfig(String metronomeCustomerId, String salesforceAccountId) {
        try {
            HttpRequest httpRequest = new HttpRequest();
            httpRequest.setEndpoint(getApiBaseUrl() + '/customers/' + metronomeCustomerId + '/updateConfig');
            httpRequest.setMethod('POST');
            httpRequest.setHeader('Authorization', 'Bearer ' + getApiToken());
            httpRequest.setHeader('Content-Type', 'application/json');
            httpRequest.setTimeout(30000); // 30 second timeout
            
            // Prepare config data
            Map<String, Object> configData = new Map<String, Object>();
            configData.put('salesforce_account_id', salesforceAccountId);
            
            httpRequest.setBody(JSON.serialize(configData));
            
            
            Http http = new Http();
            HttpResponse response = http.send(httpRequest);
            
            
            if (response.getStatusCode() == 200 || response.getStatusCode() == 201) {
                return true;
            } else {
                return false;
            }
            
        } catch (Exception e) {
            return false;
        }
    }
    
    private static Boolean updateSalesforceAccountWithMetronomeId(String accountId, String metronomeCustomerId) {
        try {
            // Update the Account record with the Metronome Customer ID
            Account accountToUpdate = new Account(Id = accountId);
            accountToUpdate.Metronome_Customer_ID__c = metronomeCustomerId;
            
            update accountToUpdate;
            
            return true;
            
        } catch (Exception e) {
            return false;
        }
    }
    
    private static String createContract(ProvisioningRequest request, String metronomeCustomerId) {
        try {
            
            HttpRequest httpRequest = new HttpRequest();
            httpRequest.setEndpoint(getApiBaseUrl() + '/contracts/create');
            httpRequest.setMethod('POST');
            httpRequest.setHeader('Authorization', 'Bearer ' + getApiToken());
            httpRequest.setHeader('Content-Type', 'application/json');
            httpRequest.setTimeout(30000); // 30 second timeout
            
            // Prepare contract data
            Map<String, Object> contractData = new Map<String, Object>();
            contractData.put('customer_id', metronomeCustomerId);
            contractData.put('name', request.opportunityName);
            // Get rate card ID/alias from the request data
            String rateCardValue = request.metronomeRateCardAlias;
            if (String.isBlank(rateCardValue)) {
                return null;
            }
            
            // Determine if it's a UUID or alias and use appropriate field
            if (isValidUUID(rateCardValue)) {
                contractData.put('rate_card_id', rateCardValue);
            } else {
                contractData.put('rate_card_alias', rateCardValue);
            }
            
            // Set starting date - use contract start date or current date
            String startingAt;
            if (request.contractStartDate != null) {
                try {
                    Date contractDate;
                    if (request.contractStartDate.contains('/')) {
                        String[] dateParts = request.contractStartDate.split('/');
                        Integer month = Integer.valueOf(dateParts[0]);
                        Integer day = Integer.valueOf(dateParts[1]);
                        Integer year = Integer.valueOf(dateParts[2]);
                        contractDate = Date.newInstance(year, month, day);
                    } else {
                        contractDate = Date.valueOf(request.contractStartDate);
                    }
                    startingAt = DateTime.newInstance(contractDate, Time.newInstance(0, 0, 0, 0)).format('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\'');
                } catch (Exception e) {
                    startingAt = DateTime.now().format('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\'');
                }
            } else {
                startingAt = DateTime.now().format('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\'');
            }
            contractData.put('starting_at', startingAt);
            
            // Add contract end date (ending_before)
            if (String.isNotBlank(request.contractEndDate)) {
                try {
                    Date endDate;
                    if (request.contractEndDate.contains('/')) {
                        // Handle M/d/yyyy format (e.g., "8/1/2025")
                        String[] dateParts = request.contractEndDate.split('/');
                        Integer month = Integer.valueOf(dateParts[0]);
                        Integer day = Integer.valueOf(dateParts[1]);
                        Integer year = Integer.valueOf(dateParts[2]);
                        endDate = Date.newInstance(year, month, day);
                    } else {
                        // Handle yyyy-MM-dd format
                        endDate = Date.valueOf(request.contractEndDate);
                    }
                    String endingBefore = DateTime.newInstance(endDate, Time.newInstance(0, 0, 0, 0)).format('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\'');
                    contractData.put('ending_before', endingBefore);
                } catch (Exception e) {
                }
            }
            
            // Prepare overrides array
            List<Map<String, Object>> overrides = prepareOverrides(request);
            contractData.put('overrides', overrides);
            
            // Prepare commits array
            List<Map<String, Object>> commits = prepareCommits(request);
            contractData.put('commits', commits);
            
            // Prepare subscriptions array
            List<Map<String, Object>> subscriptions = prepareSubscriptions(request);
            contractData.put('subscriptions', subscriptions);
            
            // Prepare recurring credits for CoreWeave product (if applicable)
            List<Map<String, Object>> recurringCredits = prepareRecurringCredits(request);
            if (!recurringCredits.isEmpty()) {
                contractData.put('recurring_credits', recurringCredits);
            }
            
            httpRequest.setBody(JSON.serialize(contractData));
            
            // Log the complete contract payload
            
            Http http = new Http();
            HttpResponse response = http.send(httpRequest);
            
            
            if (response.getStatusCode() == 200 || response.getStatusCode() == 201) {
                Map<String, Object> responseData = (Map<String, Object>) JSON.deserializeUntyped(response.getBody());
                // Extract contract ID from nested data structure
                Map<String, Object> data = (Map<String, Object>) responseData.get('data');
                String contractId = (String) data.get('id');
                return contractId;
            } else {
                return null;
            }
            
        } catch (Exception e) {
            return null;
        }
    }
    
    private static List<Map<String, Object>> prepareOverrides(ProvisioningRequest request) {
        List<Map<String, Object>> overrides = new List<Map<String, Object>>();
        
        // 1. Add global discount as a multiplier override (if applicable)
        if (request.globalDiscount != null && request.globalDiscount > 0) {
            Map<String, Object> globalDiscountOverride = new Map<String, Object>();
            
            // Set starting date - use contract start date or current date
            String startingAt;
            if (request.contractStartDate != null) {
                // Convert date string to proper ISO format
                try {
                    // Handle different date formats
                    Date contractDate;
                    if (request.contractStartDate.contains('/')) {
                        // Handle M/d/yyyy format (e.g., "8/1/2025")
                        String[] dateParts = request.contractStartDate.split('/');
                        Integer month = Integer.valueOf(dateParts[0]);
                        Integer day = Integer.valueOf(dateParts[1]);
                        Integer year = Integer.valueOf(dateParts[2]);
                        contractDate = Date.newInstance(year, month, day);
                    } else {
                        // Handle yyyy-MM-dd format
                        contractDate = Date.valueOf(request.contractStartDate);
                    }
                    startingAt = DateTime.newInstance(contractDate, Time.newInstance(0, 0, 0, 0)).format('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\'');
                } catch (Exception e) {
                    startingAt = DateTime.now().format('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\'');
                }
            } else {
                startingAt = DateTime.now().format('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\'');
            }
            globalDiscountOverride.put('starting_at', startingAt);
            
            globalDiscountOverride.put('type', 'multiplier');
            
            // Convert percentage discount to multiplier (1 - discount_percentage/100)
            // For a 5% discount, multiplier should be 0.95 (1 - 0.05)
            Decimal multiplier = 1 - (request.globalDiscount / 100);
            globalDiscountOverride.put('multiplier', multiplier);
            
            // Add applicable product tags (array of product IDs where discount applies)
            if (request.discountProductIds != null && !request.discountProductIds.isEmpty()) {
                globalDiscountOverride.put('applicable_product_tags', request.discountProductIds);
            }
            
            // Add commit specificity flag
            globalDiscountOverride.put('is_commit_specific', request.isDiscountCommitSpecific != null ? request.isDiscountCommitSpecific : false);
            
            overrides.add(globalDiscountOverride);
        }
        
        // 2. Add product-specific value overwrites
        if (request.products != null) {
        for (ProductInfo product : request.products) {
            Map<String, Object> productOverride = new Map<String, Object>();
            
            // Set starting date - use contract start date or current date
            String startingAt;
            if (request.contractStartDate != null) {
                // Convert date string to proper ISO format
                try {
                    // Handle different date formats
                    Date contractDate;
                    if (request.contractStartDate.contains('/')) {
                        // Handle M/d/yyyy format (e.g., "8/1/2025")
                        String[] dateParts = request.contractStartDate.split('/');
                        Integer month = Integer.valueOf(dateParts[0]);
                        Integer day = Integer.valueOf(dateParts[1]);
                        Integer year = Integer.valueOf(dateParts[2]);
                        contractDate = Date.newInstance(year, month, day);
                    } else {
                        // Handle yyyy-MM-dd format
                        contractDate = Date.valueOf(request.contractStartDate);
                    }
                    startingAt = DateTime.newInstance(contractDate, Time.newInstance(0, 0, 0, 0)).format('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\'');
                } catch (Exception e) {
                    startingAt = DateTime.now().format('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\'');
                }
            } else {
                startingAt = DateTime.now().format('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\'');
            }
            productOverride.put('starting_at', startingAt);
            
            productOverride.put('type', 'overwrite');
            
            // Create overwrite_rate object
            Map<String, Object> overwriteRate = new Map<String, Object>();
            overwriteRate.put('rate_type', 'flat');
            overwriteRate.put('price', product.unitPrice * 100); // Convert to cents
            overwriteRate.put('quantity', product.quantity);
            overwriteRate.put('is_prorated', true);
            
            productOverride.put('overwrite_rate', overwriteRate);
            productOverride.put('entitled', true);
            // Use Metronome Product ID if available, otherwise skip this product
            if (String.isNotBlank(product.metronomeProductId)) {
                // Create override specifier with product_id and pricing_group_values
                Map<String, Object> overrideSpecifier = new Map<String, Object>();
                overrideSpecifier.put('product_id', product.metronomeProductId);
                
                // Add pricing group values if available and correctly structured
                if (String.isNotBlank(product.pricingGroupValues)) {
                    try {
                        Map<String, Object> pricingDimensions = (Map<String, Object>) JSON.deserializeUntyped(product.pricingGroupValues);
                        
                        // CoreWeave-specific product ID that requires special override handling
                        String coreweaveProductId = '07d553ae-d7c9-48eb-8b54-2929949749c7';
                        Boolean isCoreweaveProduct = product.metronomeProductId != null && 
                                                      product.metronomeProductId.equals(coreweaveProductId);
                        
                        // For subscription products, add billing frequency to the override specifier
                        if (pricingDimensions.containsKey('billing_frequency')) {
                            overrideSpecifier.put('billing_frequency', pricingDimensions.get('billing_frequency'));
                        }
                        
                        // Extract the actual pricing_group_values from the nested structure
                        if (pricingDimensions.containsKey('pricing_group_values')) {
                            Map<String, Object> pricingGroupValues = (Map<String, Object>) pricingDimensions.get('pricing_group_values');
                            overrideSpecifier.put('pricing_group_values', pricingGroupValues);
                        } else {
                        }
                        
                        // CoreWeave-specific: Ensure subscription is entitled/turned on
                        // This override ensures the CoreWeave subscription is activated
                        if (isCoreweaveProduct) {
                            productOverride.put('entitled', true);
                        }
                    } catch (Exception e) {
                    }
                } else {
                }
                
                // Add the override specifier to the override
                List<Map<String, Object>> overrideSpecifiers = new List<Map<String, Object>>();
                overrideSpecifiers.add(overrideSpecifier);
                productOverride.put('override_specifiers', overrideSpecifiers);
                
            } else {
                continue; // Skip this product
            }
            
            overrides.add(productOverride);
            }
        }
        
        
        return overrides;
    }
    
    private static List<Map<String, Object>> prepareCommits(ProvisioningRequest request) {
        List<Map<String, Object>> commits = new List<Map<String, Object>>();
        
        // Get the commit product ID from configuration
        Metronome_Config__c config = getApiConfig();
        String commitProductId = config.Commit_Product_ID__c;
        
        // Only add commits if commit product ID is configured and there are commit schedules
        if (String.isNotBlank(commitProductId) && request.commitAccessSchedules != null) {
            for (CommitScheduleInfo schedule : request.commitAccessSchedules) {
                Map<String, Object> commitMap = new Map<String, Object>();
                commitMap.put('type', 'prepaid');
                commitMap.put('name', schedule.scheduleName);
                
                // Use the commit product ID from configuration
                commitMap.put('product_id', commitProductId);
                
                // Add applicable_product_tags if available
                if (String.isNotBlank(schedule.applicableProducts)) {
                    // Split comma-separated string into array
                    List<String> applicableProductTags = new List<String>();
                    String[] tags = schedule.applicableProducts.split(',');
                    for (String tag : tags) {
                        String trimmedTag = tag.trim();
                        if (String.isNotBlank(trimmedTag)) {
                            applicableProductTags.add(trimmedTag);
                        }
                    }
                    if (!applicableProductTags.isEmpty()) {
                        commitMap.put('applicable_product_tags', applicableProductTags);
                    }
                }
                
                // Create access_schedule
                Map<String, Object> accessSchedule = new Map<String, Object>();
                List<Map<String, Object>> scheduleItems = new List<Map<String, Object>>();
                
                Map<String, Object> scheduleItem = new Map<String, Object>();
                scheduleItem.put('amount', schedule.commitAmount * 100); // Convert to cents
                
                // Format start date - convert from M/d/yyyy to yyyy-MM-dd format
                String startDate;
                if (schedule.startDate.contains('/')) {
                    String[] dateParts = schedule.startDate.split('/');
                    Integer month = Integer.valueOf(dateParts[0]);
                    Integer day = Integer.valueOf(dateParts[1]);
                    Integer year = Integer.valueOf(dateParts[2]);
                    Date startDateObj = Date.newInstance(year, month, day);
                    startDate = DateTime.newInstance(startDateObj, Time.newInstance(0, 0, 0, 0)).format('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\'');
                } else {
                    startDate = schedule.startDate + 'T00:00:00.000Z';
                }
                scheduleItem.put('starting_at', startDate);
                
                // Format end date - convert from M/d/yyyy to yyyy-MM-dd format
                String endDate;
                if (schedule.endDate.contains('/')) {
                    String[] dateParts = schedule.endDate.split('/');
                    Integer month = Integer.valueOf(dateParts[0]);
                    Integer day = Integer.valueOf(dateParts[1]);
                    Integer year = Integer.valueOf(dateParts[2]);
                    Date endDateObj = Date.newInstance(year, month, day);
                    endDate = DateTime.newInstance(endDateObj, Time.newInstance(0, 0, 0, 0)).format('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\'');
                } else {
                    endDate = schedule.endDate + 'T00:00:00.000Z';
                }
                scheduleItem.put('ending_before', endDate);
                
                scheduleItems.add(scheduleItem);
                accessSchedule.put('schedule_items', scheduleItems);
                commitMap.put('access_schedule', accessSchedule);
                
                // Create invoice_schedule
                Map<String, Object> invoiceSchedule = new Map<String, Object>();
                List<Map<String, Object>> invoiceScheduleItems = new List<Map<String, Object>>();
                
                Map<String, Object> invoiceScheduleItem = new Map<String, Object>();
                invoiceScheduleItem.put('amount', schedule.commitAmount * 100); // Convert to cents
                invoiceScheduleItem.put('timestamp', startDate); // Use start date as timestamp
                
                invoiceScheduleItems.add(invoiceScheduleItem);
                invoiceSchedule.put('schedule_items', invoiceScheduleItems);
                commitMap.put('invoice_schedule', invoiceSchedule);
                
                // Set priority
                commitMap.put('priority', 10);
                
                commits.add(commitMap);
            }
        }
        
        return commits;
    }
    
    /**
     * Prepare subscriptions array for subscription products
     */
    private static List<Map<String, Object>> prepareSubscriptions(ProvisioningRequest request) {
        List<Map<String, Object>> subscriptions = new List<Map<String, Object>>();
        
        // CoreWeave-specific product ID that requires special subscription handling (ARREARS billing)
        String coreweaveProductId = '07d553ae-d7c9-48eb-8b54-2929949749c7';
        
        // Process products to find subscription products
        if (request.products != null) {
            for (ProductInfo product : request.products) {
                // Check if product family is SUBSCRIPTION
                if (String.isNotBlank(product.productFamily) && 
                    product.productFamily.equalsIgnoreCase('SUBSCRIPTION')) {
                    
                    // Extract billing frequency from pricing group values
                    String billingFrequency = extractBillingFrequency(product.pricingGroupValues);
                    
                    if (String.isNotBlank(billingFrequency) && String.isNotBlank(product.metronomeProductId)) {
                        Map<String, Object> subscription = new Map<String, Object>();
                        
                        // Create subscription_rate object
                        Map<String, Object> subscriptionRate = new Map<String, Object>();
                        subscriptionRate.put('billing_frequency', billingFrequency.toLowerCase());
                        subscriptionRate.put('product_id', product.metronomeProductId);
                        
                        // Check if this is the CoreWeave product that requires special handling
                        Boolean isCoreweaveProduct = product.metronomeProductId.equals(coreweaveProductId);
                        
                        if (isCoreweaveProduct) {
                            // CoreWeave-specific subscription configuration:
                            // - Uses ARREARS collection schedule (billed after usage)
                            // - Uses BILL_ON_NEXT_COLLECTION_DATE invoice behavior
                            // - Includes temporary_id for linking with recurring credits
                            Map<String, Object> proration = new Map<String, Object>();
                            proration.put('is_prorated', true);
                            proration.put('invoice_behavior', 'BILL_ON_NEXT_COLLECTION_DATE');
                            
                            subscription.put('subscription_rate', subscriptionRate);
                            subscription.put('collection_schedule', 'ARREARS');
                            subscription.put('proration', proration);
                            subscription.put('initial_quantity', product.quantity != null ? product.quantity : 1);
                            
                            String startingAt = formatDateToISO8601(request.contractStartDate);
                            if (String.isNotBlank(startingAt)) {
                                subscription.put('starting_at', startingAt);
                            }
                            subscription.put('temporary_id', 'temp-id-0');
                            
                        } else {
                            // Standard subscription handling for all other products
                            Map<String, Object> proration = new Map<String, Object>();
                            proration.put('is_prorated', true);
                            proration.put('invoice_behavior', 'bill_immediately');
                            
                            subscription.put('subscription_rate', subscriptionRate);
                            subscription.put('collection_schedule', 'advance');
                            subscription.put('proration', proration);
                            subscription.put('initial_quantity', product.quantity != null ? product.quantity : 1);
                            
                            // Add contract-aligned dates (convert to ISO 8601 format)
                            String startingAt = formatDateToISO8601(request.contractStartDate);
                            if (String.isNotBlank(startingAt)) {
                                subscription.put('starting_at', startingAt);
                            }
                            String endingBefore = formatDateToISO8601(request.contractEndDate);
                            if (String.isNotBlank(endingBefore)) {
                                subscription.put('ending_before', endingBefore);
                            }
                        }
                        
                        subscriptions.add(subscription);
                    } else {
                        // Missing billing frequency or Metronome product ID - skipping subscription
                    }
                }
            }
        }
        
        return subscriptions;
    }
    
    /**
     * Extract billing frequency from pricing group values JSON
     */
    private static String extractBillingFrequency(String pricingGroupValues) {
        if (String.isBlank(pricingGroupValues)) {
            return null;
        }
        
        try {
            Map<String, Object> pricingGroup = (Map<String, Object>) JSON.deserializeUntyped(pricingGroupValues);
            return (String) pricingGroup.get('billing_frequency');
        } catch (Exception e) {
            return null;
        }
    }
    
    /**
     * Prepare recurring credits array for CoreWeave product subscription
     * This creates recurring credits that are linked to the CoreWeave subscription via subscription_config
     */
    private static List<Map<String, Object>> prepareRecurringCredits(ProvisioningRequest request) {
        List<Map<String, Object>> recurringCredits = new List<Map<String, Object>>();
        
        // CoreWeave-specific product ID
        String coreweaveProductId = '07d553ae-d7c9-48eb-8b54-2929949749c7';
        
        // Get the commit product ID from configuration (same as used in prepareCommits)
        Metronome_Config__c config = getApiConfig();
        String commitProductId = '83a0c7eb-a9e5-4ff9-9090-395af2e552f2';
        
        // Credit type ID for CoreWeave (using same as commit product ID)
        String creditTypeId = '2714e483-4ff1-48e4-9e25-ac732e8f24f2';
        
        // Check if we have the CoreWeave product
        if (request.products != null) {
            for (ProductInfo product : request.products) {
                if (String.isNotBlank(product.metronomeProductId) && 
                    product.metronomeProductId.equals(coreweaveProductId)) {
                    
                    // Calculate access amount: 720 * 3 * 100 (CoreWeave-specific calculation)
                    // This represents the recurring credit amount in cents
                    Decimal accessAmount = 720 * 3 * 100;
                    
                    Map<String, Object> recurringCredit = new Map<String, Object>();
                    recurringCredit.put('product_id', commitProductId);
                    
                    // Create access_amount object
                    Map<String, Object> accessAmountObj = new Map<String, Object>();
                    accessAmountObj.put('unit_price', accessAmount);
                    accessAmountObj.put('credit_type_id', creditTypeId);
                    recurringCredit.put('access_amount', accessAmountObj);
                    
                    // Create commit_duration object
                    Map<String, Object> commitDuration = new Map<String, Object>();
                    commitDuration.put('value', 1);
                    commitDuration.put('unit', 'PERIODS');
                    recurringCredit.put('commit_duration', commitDuration);
                    
                    String startingAt = formatDateToISO8601(request.contractStartDate);
                    if (String.isNotBlank(startingAt)) {
                        recurringCredit.put('starting_at', startingAt);
                    }
                    recurringCredit.put('priority', 1);
                    
                    // Create specifiers array with hardcoded CoreWeave SKU
                    List<Map<String, Object>> specifiers = new List<Map<String, Object>>();
                    Map<String, Object> specifier = new Map<String, Object>();
                    Map<String, Object> pricingGroupValues = new Map<String, Object>();
                    pricingGroupValues.put('sku', 'gh200_480gb');
                    specifier.put('pricing_group_values', pricingGroupValues);
                    specifiers.add(specifier);
                    recurringCredit.put('specifiers', specifiers);
                    
                    recurringCredit.put('rate_type', 'commit_rate');
                    
                    // Create subscription_config object to link this recurring credit to the CoreWeave subscription
                    // The subscription_id 'temp-id-0' must match the temporary_id in the subscription
                    Map<String, Object> subscriptionConfig = new Map<String, Object>();
                    subscriptionConfig.put('subscription_id', 'temp-id-0');
                    subscriptionConfig.put('allocation', 'POOLED');
                    
                    Map<String, Object> applySeatIncreaseConfig = new Map<String, Object>();
                    applySeatIncreaseConfig.put('is_prorated', true);
                    subscriptionConfig.put('apply_seat_increase_config', applySeatIncreaseConfig);
                    
                    recurringCredit.put('subscription_config', subscriptionConfig);
                    
                    recurringCredits.add(recurringCredit);
                    
                    break; // Only process first occurrence
                }
            }
        }
        
        return recurringCredits;
    }
    
    /**
     * Extract SKU from pricing group values JSON (used for CoreWeave recurring credits)
     */
    private static String extractSkuFromPricingGroupValues(String pricingGroupValues) {
        if (String.isBlank(pricingGroupValues)) {
            return null;
        }
        
        try {
            Map<String, Object> pricingGroup = (Map<String, Object>) JSON.deserializeUntyped(pricingGroupValues);
            // Check if SKU is at the root level
            if (pricingGroup.containsKey('sku')) {
                return (String) pricingGroup.get('sku');
            }
            // Check if SKU is nested in pricing_group_values
            if (pricingGroup.containsKey('pricing_group_values')) {
                Object nestedObj = pricingGroup.get('pricing_group_values');
                if (nestedObj instanceof Map<String, Object>) {
                    Map<String, Object> nestedValues = (Map<String, Object>) nestedObj;
                    if (nestedValues.containsKey('sku')) {
                        return (String) nestedValues.get('sku');
                    }
                }
            }
            return null;
        } catch (Exception e) {
            return null;
        }
    }
    
    /**
     * Helper method to format a date to ISO 8601 format
     */
    private static String formatDateToISO8601(String dateString) {
        if (String.isBlank(dateString)) {
            return null;
        }
        
        try {
            // Handle different date formats
            Date dateValue;
            if (dateString.contains('/')) {
                // Handle M/D/YYYY format (e.g., "9/1/2025")
                String[] parts = dateString.split('/');
                if (parts.size() == 3) {
                    Integer month = Integer.valueOf(parts[0]);
                    Integer day = Integer.valueOf(parts[1]);
                    Integer year = Integer.valueOf(parts[2]);
                    dateValue = Date.newInstance(year, month, day);
                } else {
                    throw new IllegalArgumentException('Invalid date format: ' + dateString);
                }
            } else {
                // Handle YYYY-MM-DD format
                dateValue = Date.valueOf(dateString);
            }
            
            DateTime dateTimeValue = DateTime.newInstance(dateValue, Time.newInstance(0, 0, 0, 0));
            return dateTimeValue.format('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\'');
        } catch (Exception e) {
            return dateString; // Return original if formatting fails
        }
    }
    
    /**
     * Helper method to check if a string is a valid UUID
     */
    private static Boolean isValidUUID(String value) {
        if (String.isBlank(value)) {
            return false;
        }
        
        // UUID pattern: 8-4-4-4-12 hexadecimal characters
        String uuidPattern = '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
        return Pattern.matches(uuidPattern, value);
    }
}
