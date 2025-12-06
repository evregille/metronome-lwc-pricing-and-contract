public with sharing class MetronomeApiController {
    
    private static final String CONFIG_NAME = 'Default';
    private static final String DEFAULT_API_BASE_URL = 'https://api.metronome.com/v1';
    
    /**
     * Get API configuration from Custom Setting
     */
    private static Metronome_Config__c getApiConfig() {
        List<Metronome_Config__c> configs = [SELECT Id, API_Token__c, API_Base_URL__c, Default_Rate_Card_ID__c, Commit_Product_ID__c 
                                            FROM Metronome_Config__c 
                                            LIMIT 1];
        if (configs.isEmpty()) {
            throw new AuraHandledException('Metronome API configuration not found. Please configure the API settings first.');
        }
        Metronome_Config__c config = configs[0];
        if (String.isBlank(config.API_Token__c)) {
            throw new AuraHandledException('Metronome API Token is not configured. Please set up the API configuration first.');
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
    
    @AuraEnabled(cacheable=false)
    public static MetronomeRateCardsResponse fetchMetronomeRateCards() {
        try {
            // Create HTTP request
            HttpRequest req = new HttpRequest();
            req.setEndpoint(getApiBaseUrl() + '/contract-pricing/rate-cards/list');
            req.setMethod('POST');
            req.setHeader('Authorization', 'Bearer ' + getApiToken());
            req.setHeader('Content-Type', 'application/json');
            req.setBody('{}');
            req.setTimeout(30000); // 30 second timeout
            
            // Send the request
            Http http = new Http();
            HttpResponse res = http.send(req);
            
            // Handle the response
            
            if (res.getStatusCode() == 200) {
                try {
                    MetronomeRateCardsResponse response = (MetronomeRateCardsResponse) JSON.deserialize(res.getBody(), MetronomeRateCardsResponse.class);
                    return response;
                } catch (Exception deserializeException) {
                    throw new AuraHandledException('Failed to parse rate cards response: ' + deserializeException.getMessage());
                }
            } else {
                String errorMsg = 'API Error: ' + res.getStatusCode() + ' - ' + res.getBody();
                throw new AuraHandledException(errorMsg);
            }
            
        } catch (Exception e) {
            throw new AuraHandledException('Error fetching Metronome rate cards: ' + e.getMessage());
        }
    }

    // Test method for debugging
    public static void testRateCardsAPI() {
        try {
            MetronomeRateCardsResponse response = fetchMetronomeRateCards();
        } catch (Exception e) {
        }
    }

    @AuraEnabled(cacheable=false)
    public static MetronomeRatesResponse fetchMetronomeRates(String rateCardId, String at) {
        try {
            // Create HTTP request
            HttpRequest req = new HttpRequest();
            req.setEndpoint(getApiBaseUrl() + '/contract-pricing/rate-cards/getRates');
            req.setMethod('POST');
            req.setHeader('Authorization', 'Bearer ' + getApiToken());
            req.setHeader('Content-Type', 'application/json');
            
            // Create request body
            Map<String, Object> requestBody = new Map<String, Object>();
            requestBody.put('rate_card_id', rateCardId);
            if (String.isNotBlank(at)) {
                requestBody.put('at', at);
            } else {
                // Use current date rounded to the day
                Datetime now = Datetime.now();
                String currentDate = now.format('yyyy-MM-dd') + 'T00:00:00.000Z';
                requestBody.put('at', currentDate);
            }
            
            req.setBody(JSON.serialize(requestBody));
            req.setTimeout(30000); // 30 second timeout
            
            // Send the request
            Http http = new Http();
            HttpResponse res = http.send(req);
            
            // Handle the response
            
            if (res.getStatusCode() == 200) {
                try {
                    MetronomeRatesResponse response = (MetronomeRatesResponse) JSON.deserialize(res.getBody(), MetronomeRatesResponse.class);
                    // Map the 'data' array to 'rates' for the LWC component
                    if (response.data != null) {
                        response.rates = response.data;
                    }
                    
                    // Add sync status to each rate
                    return response;
                } catch (Exception deserializeException) {
                    throw new AuraHandledException('Failed to parse rates response: ' + deserializeException.getMessage());
                }
            } else {
                String errorMsg = 'API Error: ' + res.getStatusCode() + ' - ' + res.getBody();
                throw new AuraHandledException(errorMsg);
            }
            
        } catch (Exception e) {
            throw new AuraHandledException('Error fetching Metronome rates: ' + e.getMessage());
        }
    }

    @AuraEnabled
    public static List<Map<String, Object>> getPriceBookEntries(String rateCardId) {
        try {
            
            // Check if there's an existing price book for this rate card
            List<Pricebook2> existingPriceBooks = [
                SELECT Id, Name, Metronome_Rate_Card_Alias__c 
                FROM Pricebook2 
                WHERE Metronome_Rate_Card_Alias__c = :rateCardId 
                LIMIT 1
            ];

            if (existingPriceBooks.isEmpty()) {
                return new List<Map<String, Object>>();
            }


            // Get ALL price book entries for this price book (including inactive ones for debugging)
            List<PricebookEntry> allPriceBookEntries = [
                SELECT Id, Product2Id, Product2.ProductCode, UnitPrice, IsActive
                FROM PricebookEntry 
                WHERE Pricebook2Id = :existingPriceBooks[0].Id
                ORDER BY Product2.ProductCode, IsActive DESC
            ];

            for (PricebookEntry entry : allPriceBookEntries) {
            }

            // Get only active price book entries
            List<PricebookEntry> priceBookEntries = [
                SELECT Id, Product2Id, Product2.ProductCode, UnitPrice
                FROM PricebookEntry 
                WHERE Pricebook2Id = :existingPriceBooks[0].Id AND IsActive = true
            ];


            // Convert to list of maps for easy comparison in LWC
            List<Map<String, Object>> entries = new List<Map<String, Object>>();
            for (PricebookEntry entry : priceBookEntries) {
                Map<String, Object> entryMap = new Map<String, Object>();
                entryMap.put('productCode', entry.Product2.ProductCode);
                entryMap.put('unitPrice', entry.UnitPrice);
                entries.add(entryMap);
            }

            return entries;
        } catch (Exception e) {
            return new List<Map<String, Object>>();
        }
    }

    @AuraEnabled(cacheable=true)
    public static Map<String, Object> checkExistingPriceBook(String rateCardId) {
        try {
            // Always use the rate card ID to find the existing price book
            String searchValue = rateCardId;
            
            // Find the existing price book
            List<Pricebook2> existingPriceBooks = [
                SELECT Id, Name, Description, Metronome_Rate_Card_Alias__c, CreatedDate, LastModifiedDate
                FROM Pricebook2 
                WHERE Metronome_Rate_Card_Alias__c = :searchValue
                ORDER BY CreatedDate DESC
            ];
            
            Map<String, Object> result = new Map<String, Object>();
            result.put('hasExistingPriceBook', !existingPriceBooks.isEmpty());
            result.put('searchValue', searchValue);
            
            if (!existingPriceBooks.isEmpty()) {
                Pricebook2 existingPriceBook = existingPriceBooks[0];
                Map<String, Object> priceBookInfo = new Map<String, Object>();
                priceBookInfo.put('id', existingPriceBook.Id);
                priceBookInfo.put('name', existingPriceBook.Name);
                priceBookInfo.put('description', existingPriceBook.Description);
                priceBookInfo.put('alias', existingPriceBook.Metronome_Rate_Card_Alias__c);
                priceBookInfo.put('createdDate', existingPriceBook.CreatedDate);
                priceBookInfo.put('lastModifiedDate', existingPriceBook.LastModifiedDate);
                result.put('existingPriceBook', priceBookInfo);
            }
            
            return result;
            
        } catch (Exception e) {
            Map<String, Object> errorResult = new Map<String, Object>();
            errorResult.put('hasExistingPriceBook', false);
            errorResult.put('error', e.getMessage());
            return errorResult;
        }
    }

    @AuraEnabled(cacheable=false)
    public static String createPriceBookFromMetronomeRates(String rateCardId) {
        try {
            // Fetch the rates for the selected rate card
            MetronomeRatesResponse ratesResponse = fetchMetronomeRates(rateCardId, null);
            List<MetronomeRate> rates = ratesResponse.rates;
            
            if (rates == null || rates.isEmpty()) {
                throw new AuraHandledException('No rates found for the selected rate card');
            }
            
            // Get the rate card name for the price book
            String rateCardName = 'Metronome Rate Card - ' + rateCardId;
            
            try {
                MetronomeRateCardsResponse rateCardsResponse = fetchMetronomeRateCards();
                for (MetronomeRateCard card : rateCardsResponse.data) {
                    if (card.id == rateCardId) {
                        rateCardName = 'Metronome - ' + card.name;
                        break;
                    }
                }
            } catch (Exception e) {
            }
            
            // Create the Price Book
            Pricebook2 priceBook = new Pricebook2();
            priceBook.Name = rateCardName;
            priceBook.Description = 'Price book created from Metronome rate card: ' + rateCardId;
            priceBook.IsActive = true;
            priceBook.Metronome_Rate_Card_Alias__c = rateCardId; // Always use the rate card ID
            
            insert priceBook;
            
            // Get the standard price book ID
            Pricebook2 standardPriceBook = [SELECT Id FROM Pricebook2 WHERE IsStandard = true LIMIT 1];
            
            // Create unique products for each rate (each dimension combination gets its own product)
            List<Product2> productsToInsert = new List<Product2>();
            Map<String, Product2> productMap = new Map<String, Product2>();
            
            for (MetronomeRate rate : rates) {
                if (rate.rate != null && rate.rate.price != null) {
                    // Generate unique product identifier for this rate
                    String productIdentifier = rate.product_id;
                    if (String.isNotBlank(rate.billing_frequency)) {
                        productIdentifier += '_' + rate.billing_frequency;
                    }
                    if (rate.pricing_group_values != null && !rate.pricing_group_values.isEmpty()) {
                        // Create a hash of the pricing group values for the identifier (with sorted keys)
                        String keysHash = generatePricingGroupHash(rate.pricing_group_values);
                        productIdentifier += '_' + keysHash;
                        // Debug logging for product creation
                        System.debug('Creating product - Product ID: ' + rate.product_id + ' | Pricing Group Values: ' + JSON.serialize(rate.pricing_group_values) + ' | Generated Hash: ' + keysHash + ' | Full ProductCode: ' + productIdentifier);
                    }
                    
                    // Create Product2 record for this rate
                    Product2 product = new Product2();
                    product.Name = generateEnhancedProductName(rate);
                    product.Description = 'Metronome product: ' + rate.product_name;
                    product.ProductCode = productIdentifier; // Use unique identifier
                    product.IsActive = true;
                    product.Family = determineProductFamily(rate); // Set Product Family based on rate type and billing frequency
                    product.Metronome_Product_ID__c = rate.product_id; // Store Metronome product ID
                    
                    // Set pricing dimensions as JSON
                    String pricingDimensionsJson = generatePricingDimensionsJson(rate);
                    product.Metronome_Pricing_Dimensions__c = pricingDimensionsJson;
                    
                    productsToInsert.add(product);
                    productMap.put(productIdentifier, product);
                }
            }
            
            // Insert products
            insert productsToInsert;
            
            // Create price book entries - Standard price book entries first
            List<PricebookEntry> standardEntries = new List<PricebookEntry>();
            List<PricebookEntry> customEntries = new List<PricebookEntry>();
            
            // Get existing price book entries to avoid duplicates
            // We need to check for existing entries with the same product + dimensions combination
            Set<String> existingStandardEntries = new Set<String>();
            Set<String> existingCustomEntries = new Set<String>();
            
            for (PricebookEntry existingEntry : [SELECT Product2Id, Pricebook2Id, Metronome_Billing_Frequency__c, Metronome_Pricing_Group_Keys__c FROM PricebookEntry 
                                               WHERE Pricebook2Id = :standardPriceBook.Id OR Pricebook2Id = :priceBook.Id]) {
                String entryKey = existingEntry.Product2Id + '|' + existingEntry.Metronome_Billing_Frequency__c + '|' + existingEntry.Metronome_Pricing_Group_Keys__c;
                if (existingEntry.Pricebook2Id == standardPriceBook.Id) {
                    existingStandardEntries.add(entryKey);
                }
                if (existingEntry.Pricebook2Id == priceBook.Id) {
                    existingCustomEntries.add(entryKey);
                }
            }
            
            // Create price book entries for each rate (one entry per product)
            for (MetronomeRate rate : rates) {
                if (rate.rate != null && rate.rate.price != null) {
                    // Generate the same unique product identifier used for product creation
                    String productIdentifier = rate.product_id;
                    if (String.isNotBlank(rate.billing_frequency)) {
                        productIdentifier += '_' + rate.billing_frequency;
                    }
                    if (rate.pricing_group_values != null && !rate.pricing_group_values.isEmpty()) {
                        String keysHash = generatePricingGroupHash(rate.pricing_group_values);
                        productIdentifier += '_' + keysHash;
                    }
                    
                    Product2 product = productMap.get(productIdentifier);
                    
                    if (product != null) {
                        // Generate pricing dimensions display
                        String pricingDimensions = generatePricingDimensionsDisplay(rate);
                        String entryKey = product.Id + '|' + rate.billing_frequency + '|' + JSON.serialize(rate.pricing_group_values);
                        
                        // Create entry for the standard price book first (if not already exists)
                        if (!existingStandardEntries.contains(entryKey)) {
                            PricebookEntry standardEntry = new PricebookEntry();
                            standardEntry.Pricebook2Id = standardPriceBook.Id;
                            standardEntry.Product2Id = product.Id;
                            standardEntry.UnitPrice = convertMetronomePriceToSalesforcePrice(rate);
                            standardEntry.IsActive = true;
                            standardEntry.Metronome_Billing_Frequency__c = rate.billing_frequency;
                            standardEntry.Metronome_Pricing_Group_Keys__c = JSON.serialize(rate.pricing_group_values);
                            standardEntry.Metronome_Dimensions_Display__c = pricingDimensions;
                            standardEntries.add(standardEntry);
                        }
                        
                        // Create entry for the custom price book (if not already exists)
                        if (!existingCustomEntries.contains(entryKey)) {
                            PricebookEntry customEntry = new PricebookEntry();
                            customEntry.Pricebook2Id = priceBook.Id;
                            customEntry.Product2Id = product.Id;
                            customEntry.UnitPrice = convertMetronomePriceToSalesforcePrice(rate);
                            customEntry.IsActive = true;
                            customEntry.Metronome_Billing_Frequency__c = rate.billing_frequency;
                            customEntry.Metronome_Pricing_Group_Keys__c = JSON.serialize(rate.pricing_group_values);
                            customEntry.Metronome_Dimensions_Display__c = pricingDimensions;
                            customEntries.add(customEntry);
                        }
                    }
                }
            }
            
            // Insert standard price book entries
            if (!standardEntries.isEmpty()) {
                insert standardEntries;
            }
            
            // Insert custom price book entries
            if (!customEntries.isEmpty()) {
                insert customEntries;
            }
            
            return 'Successfully created price book "' + priceBook.Name + '" with ' + productsToInsert.size() + 
                   ' products and ' + (standardEntries.size() + customEntries.size()) + ' price entries.';
            
        } catch (Exception e) {
            throw new AuraHandledException('Error creating price book: ' + e.getMessage());
        }
    }

    @AuraEnabled(cacheable=false)
    public static String refreshPriceBookFromMetronomeRates(String rateCardId) {
        try {
            // Always use the rate card ID to find the existing price book
            String searchValue = rateCardId;
            
            // Find the existing price book
            List<Pricebook2> existingPriceBooks = [
                SELECT Id, Name, Description, Metronome_Rate_Card_Alias__c
                FROM Pricebook2 
                WHERE Metronome_Rate_Card_Alias__c = :searchValue
                ORDER BY CreatedDate DESC
            ];
            
            if (existingPriceBooks.isEmpty()) {
                throw new AuraHandledException('No existing price book found for rate card: ' + rateCardId);
            }
            
            Pricebook2 existingPriceBook = existingPriceBooks[0];
            
            // Fetch the latest rates from Metronome
            MetronomeRatesResponse ratesResponse = fetchMetronomeRates(rateCardId, null);
            List<MetronomeRate> newRates = ratesResponse.rates;
            
            if (newRates == null || newRates.isEmpty()) {
                throw new AuraHandledException('No rates found for the selected rate card');
            }
            
            // Get the standard price book ID
            Pricebook2 standardPriceBook = [SELECT Id FROM Pricebook2 WHERE IsStandard = true LIMIT 1];
            
            // Create unique product identifiers for each rate (same logic as create method)
            Map<String, MetronomeRate> newRatesByUniqueKey = new Map<String, MetronomeRate>();
            for (MetronomeRate rate : newRates) {
                if (rate.rate != null && rate.rate.price != null) {
                    // Generate unique product identifier for this rate
                    String productIdentifier = rate.product_id;
                    if (String.isNotBlank(rate.billing_frequency)) {
                        productIdentifier += '_' + rate.billing_frequency;
                    }
                    if (rate.pricing_group_values != null && !rate.pricing_group_values.isEmpty()) {
                        String keysHash = generatePricingGroupHash(rate.pricing_group_values);
                        productIdentifier += '_' + keysHash;
                    }
                    newRatesByUniqueKey.put(productIdentifier, rate);
                }
            }
            
            // Get existing products and price book entries for both custom and standard price books
            List<PricebookEntry> existingEntries = [
                SELECT Id, Product2Id, Product2.ProductCode, Product2.Name, Product2.Metronome_Product_ID__c, UnitPrice, IsActive,
                       Metronome_Billing_Frequency__c, Metronome_Pricing_Group_Keys__c, Metronome_Dimensions_Display__c,
                       Pricebook2Id, Pricebook2.IsStandard
                FROM PricebookEntry 
                WHERE Pricebook2Id = :existingPriceBook.Id OR Pricebook2Id = :standardPriceBook.Id
            ];
            
            // Create maps for easier lookup (separate for custom and standard)
            Map<String, PricebookEntry> existingCustomEntriesByProductCode = new Map<String, PricebookEntry>();
            Map<String, PricebookEntry> existingStandardEntriesByProductCode = new Map<String, PricebookEntry>();
            Map<String, Product2> existingProductsByCode = new Map<String, Product2>();
            // Also create a map by product_id + pricing_group_values for finding products with old ProductCodes
            Map<String, Product2> existingProductsByKey = new Map<String, Product2>();
            Map<String, PricebookEntry> existingEntriesByKey = new Map<String, PricebookEntry>();
            
            for (PricebookEntry entry : existingEntries) {
                String productCode = entry.Product2.ProductCode;
                existingProductsByCode.put(productCode, entry.Product2);
                
                // Create lookup key from product ID and pricing group values
                String lookupKey = entry.Product2.Metronome_Product_ID__c;
                if (String.isNotBlank(entry.Metronome_Pricing_Group_Keys__c)) {
                    // Parse and sort the pricing group values to create consistent key
                    try {
                        Map<String, Object> pricingGroupValues = (Map<String, Object>) JSON.deserializeUntyped(entry.Metronome_Pricing_Group_Keys__c);
                        String sortedHash = generatePricingGroupHash(pricingGroupValues);
                        lookupKey += '_' + sortedHash;
                    } catch (Exception e) {
                        // If parsing fails, use the raw JSON string hash as fallback
                        lookupKey += '_' + String.valueOf(entry.Metronome_Pricing_Group_Keys__c.hashCode());
                    }
                }
                existingProductsByKey.put(lookupKey, entry.Product2);
                existingEntriesByKey.put(lookupKey, entry);
                
                if (entry.Pricebook2.IsStandard) {
                    existingStandardEntriesByProductCode.put(productCode, entry);
                } else {
                    existingCustomEntriesByProductCode.put(productCode, entry);
                }
            }
            
            // Track operations for summary
            Integer productsAdded = 0;
            Integer productsUpdated = 0;
            Integer priceEntriesAdded = 0;
            Integer priceEntriesUpdated = 0;
            Integer priceEntriesRemoved = 0;
            
            // Process new/updated products
            List<Product2> productsToInsert = new List<Product2>();
            List<Product2> productsToUpdate = new List<Product2>();
            List<PricebookEntry> entriesToInsert = new List<PricebookEntry>();
            List<PricebookEntry> entriesToUpdate = new List<PricebookEntry>();
            List<PricebookEntry> standardEntriesToInsert = new List<PricebookEntry>();
            List<PricebookEntry> standardEntriesToUpdate = new List<PricebookEntry>();
            
            // Map to store new products by identifier for price book entry creation
            Map<String, Product2> newProductsByCode = new Map<String, Product2>();
            
            Set<String> processedProductCodes = new Set<String>();
            
            for (String productIdentifier : newRatesByUniqueKey.keySet()) {
                MetronomeRate rate = newRatesByUniqueKey.get(productIdentifier);
                processedProductCodes.add(productIdentifier);
                
                Product2 existingProduct = null;
                if (existingProductsByCode.containsKey(productIdentifier)) {
                    // Found by new ProductCode format
                    existingProduct = existingProductsByCode.get(productIdentifier);
                } else if (existingProductsByKey.containsKey(productIdentifier)) {
                    // Found by product_id + pricing_group_values (product might have old ProductCode)
                    existingProduct = existingProductsByKey.get(productIdentifier);
                }
                
                if (existingProduct != null) {
                    // Update existing product - ALWAYS update ProductCode to ensure it matches new format
                    if (existingProduct.ProductCode != productIdentifier) {
                        System.debug('Updating ProductCode from "' + existingProduct.ProductCode + '" to "' + productIdentifier + '"');
                        existingProduct.ProductCode = productIdentifier;
                    }
                    existingProduct.Name = generateEnhancedProductName(rate);
                    existingProduct.Description = 'Metronome product: ' + rate.product_name;
                    existingProduct.Family = determineProductFamily(rate); // Set Product Family based on rate type and billing frequency
                    existingProduct.Metronome_Product_ID__c = rate.product_id; // Update Metronome product ID
                    
                    // Update pricing dimensions as JSON
                    String pricingDimensionsJson = generatePricingDimensionsJson(rate);
                    existingProduct.Metronome_Pricing_Dimensions__c = pricingDimensionsJson;
                    productsToUpdate.add(existingProduct);
                    productsUpdated++;
                } else {
                    // Create new product
                    Product2 newProduct = new Product2();
                    newProduct.Name = generateEnhancedProductName(rate);
                    newProduct.Description = 'Metronome product: ' + rate.product_name;
                    newProduct.ProductCode = productIdentifier;
                    newProduct.IsActive = true;
                    newProduct.Family = determineProductFamily(rate); // Set Product Family based on rate type and billing frequency
                    newProduct.Metronome_Product_ID__c = rate.product_id; // Store Metronome product ID
                    
                    // Set pricing dimensions as JSON
                    String pricingDimensionsJson = generatePricingDimensionsJson(rate);
                    newProduct.Metronome_Pricing_Dimensions__c = pricingDimensionsJson;
                    productsToInsert.add(newProduct);
                    newProductsByCode.put(productIdentifier, newProduct); // Store for later price book entry creation
                    productsAdded++;
                }
                
                // Process price book entry for this rate
                if (rate.rate != null && rate.rate.price != null) {
                    String pricingDimensions = generatePricingDimensionsDisplay(rate);
                    
                    // Handle custom price book entry
                    PricebookEntry existingCustomEntry = existingCustomEntriesByProductCode.get(productIdentifier);
                    
                    if (existingCustomEntry != null) {
                        // Update existing custom price book entry
                        existingCustomEntry.UnitPrice = convertMetronomePriceToSalesforcePrice(rate);
                        existingCustomEntry.Metronome_Dimensions_Display__c = pricingDimensions;
                        entriesToUpdate.add(existingCustomEntry);
                        priceEntriesUpdated++;
                    } else {
                        // Create new custom price book entry - only for existing products
                        // New products will be handled after insertion
                        Product2 product = existingProductsByCode.get(productIdentifier);
                        
                        if (product != null) {
                            PricebookEntry newEntry = new PricebookEntry();
                            newEntry.Pricebook2Id = existingPriceBook.Id;
                            newEntry.Product2Id = product.Id;
                            newEntry.UnitPrice = convertMetronomePriceToSalesforcePrice(rate);
                            newEntry.IsActive = true;
                            newEntry.Metronome_Billing_Frequency__c = rate.billing_frequency;
                            newEntry.Metronome_Pricing_Group_Keys__c = JSON.serialize(rate.pricing_group_values);
                            newEntry.Metronome_Dimensions_Display__c = pricingDimensions;
                            entriesToInsert.add(newEntry);
                            priceEntriesAdded++;
                        }
                    }
                    
                    // Handle standard price book entry
                    PricebookEntry existingStandardEntry = existingStandardEntriesByProductCode.get(productIdentifier);
                    
                    if (existingStandardEntry != null) {
                        // Update existing standard price book entry
                        existingStandardEntry.UnitPrice = convertMetronomePriceToSalesforcePrice(rate);
                        existingStandardEntry.Metronome_Dimensions_Display__c = pricingDimensions;
                        standardEntriesToUpdate.add(existingStandardEntry);
                        priceEntriesUpdated++;
                    } else {
                        // Create new standard price book entry - only for existing products
                        // New products will be handled after insertion
                        Product2 product = existingProductsByCode.get(productIdentifier);
                        
                        if (product != null) {
                            PricebookEntry newStandardEntry = new PricebookEntry();
                            newStandardEntry.Pricebook2Id = standardPriceBook.Id;
                            newStandardEntry.Product2Id = product.Id;
                            newStandardEntry.UnitPrice = convertMetronomePriceToSalesforcePrice(rate);
                            newStandardEntry.IsActive = true;
                            newStandardEntry.Metronome_Billing_Frequency__c = rate.billing_frequency;
                            newStandardEntry.Metronome_Pricing_Group_Keys__c = JSON.serialize(rate.pricing_group_values);
                            newStandardEntry.Metronome_Dimensions_Display__c = pricingDimensions;
                            standardEntriesToInsert.add(newStandardEntry);
                            priceEntriesAdded++;
                        }
                    }
                }
            }
            
            // Handle product removal - deactivate products that are no longer in Metronome
            Set<String> allExistingProductCodes = existingProductsByCode.keySet();
            Set<String> productsToDeactivate = new Set<String>();
            
            for (String existingCode : allExistingProductCodes) {
                if (!processedProductCodes.contains(existingCode)) {
                    productsToDeactivate.add(existingCode);
                }
            }
            
            if (!productsToDeactivate.isEmpty()) {
                List<Product2> productsToDeactivateList = new List<Product2>();
                List<PricebookEntry> entriesToDeactivate = new List<PricebookEntry>();
                
                for (String productCode : productsToDeactivate) {
                    Product2 product = existingProductsByCode.get(productCode);
                    product.IsActive = false;
                    productsToDeactivateList.add(product);
                    
                    // Deactivate custom price book entries
                    PricebookEntry customEntry = existingCustomEntriesByProductCode.get(productCode);
                    if (customEntry != null) {
                        customEntry.IsActive = false;
                        entriesToDeactivate.add(customEntry);
                        priceEntriesRemoved++;
                    }
                    
                    // Deactivate standard price book entries
                    PricebookEntry standardEntry = existingStandardEntriesByProductCode.get(productCode);
                    if (standardEntry != null) {
                        standardEntry.IsActive = false;
                        entriesToDeactivate.add(standardEntry);
                        priceEntriesRemoved++;
                    }
                }
                
                if (!productsToDeactivateList.isEmpty()) {
                    update productsToDeactivateList;
                }
                
                if (!entriesToDeactivate.isEmpty()) {
                    update entriesToDeactivate;
                }
            }
            
            // Insert new products first
            if (!productsToInsert.isEmpty()) {
                insert productsToInsert;
                
                // Update the product map with new product IDs
                for (Product2 newProduct : productsToInsert) {
                    existingProductsByCode.put(newProduct.ProductCode, newProduct);
                }
                
                // Create price book entries for new products
                for (Product2 newProduct : productsToInsert) {
                    String productIdentifier = newProduct.ProductCode;
                    MetronomeRate rate = newRatesByUniqueKey.get(productIdentifier);
                    
                    if (rate != null && rate.rate != null && rate.rate.price != null) {
                        String pricingDimensions = generatePricingDimensionsDisplay(rate);
                        
                        // Create standard price book entry for new product FIRST (required by Salesforce)
                        PricebookEntry newStandardEntry = new PricebookEntry();
                        newStandardEntry.Pricebook2Id = standardPriceBook.Id;
                        newStandardEntry.Product2Id = newProduct.Id;
                        newStandardEntry.UnitPrice = convertMetronomePriceToSalesforcePrice(rate);
                        newStandardEntry.IsActive = true;
                        newStandardEntry.Metronome_Billing_Frequency__c = rate.billing_frequency;
                        newStandardEntry.Metronome_Pricing_Group_Keys__c = JSON.serialize(rate.pricing_group_values);
                        newStandardEntry.Metronome_Dimensions_Display__c = pricingDimensions;
                        standardEntriesToInsert.add(newStandardEntry);
                        priceEntriesAdded++;
                        
                        // Create custom price book entry for new product AFTER standard entry
                        PricebookEntry newCustomEntry = new PricebookEntry();
                        newCustomEntry.Pricebook2Id = existingPriceBook.Id;
                        newCustomEntry.Product2Id = newProduct.Id;
                        newCustomEntry.UnitPrice = convertMetronomePriceToSalesforcePrice(rate);
                        newCustomEntry.IsActive = true;
                        newCustomEntry.Metronome_Billing_Frequency__c = rate.billing_frequency;
                        newCustomEntry.Metronome_Pricing_Group_Keys__c = JSON.serialize(rate.pricing_group_values);
                        newCustomEntry.Metronome_Dimensions_Display__c = pricingDimensions;
                        entriesToInsert.add(newCustomEntry);
                        priceEntriesAdded++;
                    }
                }
            }
            
            // Update existing products
            if (!productsToUpdate.isEmpty()) {
                update productsToUpdate;
            }
            
            // Insert new standard price book entries FIRST (required by Salesforce)
            if (!standardEntriesToInsert.isEmpty()) {
                insert standardEntriesToInsert;
            }
            
            // Update existing standard price book entries
            if (!standardEntriesToUpdate.isEmpty()) {
                update standardEntriesToUpdate;
            }
            
            // Insert new custom price book entries AFTER standard entries
            if (!entriesToInsert.isEmpty()) {
                insert entriesToInsert;
            }
            
            // Update existing custom price book entries
            if (!entriesToUpdate.isEmpty()) {
                update entriesToUpdate;
            }
            
            return 'Price book refreshed successfully. Products: ' + productsAdded + ' added, ' + productsUpdated + ' updated. ' +
                   'Price entries: ' + priceEntriesAdded + ' added, ' + priceEntriesUpdated + ' updated, ' + priceEntriesRemoved + ' removed.';
            
        } catch (Exception e) {
            throw new AuraHandledException('Error refreshing price book: ' + e.getMessage());
        }
    }

    /**
     * Convert Metronome price to Salesforce price based on currency
     */
    private static Decimal convertMetronomePriceToSalesforcePrice(MetronomeRate rate) {
        if (rate.rate == null || rate.rate.price == null) {
            return 0.00000000;
        }
        
        Decimal price;
        
        // Check if the currency is USD (cents) - if so, divide by 100
        if (rate.rate.credit_type != null && 
            rate.rate.credit_type.name != null && 
            rate.rate.credit_type.name.contains('USD') && 
            rate.rate.credit_type.name.contains('cents')) {
            price = rate.rate.price / 100;
        } else {
            // For other currencies, use the price as-is
            price = rate.rate.price;
        }
        
        // Ensure 8 decimal places as supported by Salesforce
        return price.setScale(8);
    }

    // Helper method to generate pricing dimensions display string
    private static String generatePricingDimensionsDisplay(MetronomeRate rate) {
        String pricingDimensions = '';
        
        // Add billing frequency for subscription products
        if (String.isNotBlank(rate.billing_frequency)) {
            pricingDimensions += rate.billing_frequency;
        }
        
        // Add pricing group keys
        if (rate.pricing_group_values != null && !rate.pricing_group_values.isEmpty()) {
            List<String> sortedKeys = new List<String>(rate.pricing_group_values.keySet());
            sortedKeys.sort();
            for (String key : sortedKeys) {
                String value = rate.pricing_group_values.get(key);
                if (String.isNotBlank(pricingDimensions)) {
                    pricingDimensions += ' - ' + key + ':' + value;
                } else {
                    pricingDimensions += key + ':' + value;
                }
            }
        }
        
        return pricingDimensions;
    }

    // Helper method to generate pricing dimensions as JSON
    private static String generatePricingDimensionsJson(MetronomeRate rate) {
        Map<String, Object> dimensionsMap = new Map<String, Object>();
        
        // Add billing frequency for subscription products
        if (String.isNotBlank(rate.billing_frequency)) {
            dimensionsMap.put('billing_frequency', rate.billing_frequency);
        }
        
        // Add pricing group values
        if (rate.pricing_group_values != null && !rate.pricing_group_values.isEmpty()) {
            dimensionsMap.put('pricing_group_values', rate.pricing_group_values);
        }
        
        return JSON.serialize(dimensionsMap);
    }

    // Helper method to generate enhanced product name with pricing dimensions
    private static String generateEnhancedProductName(MetronomeRate rate) {
        String baseName = rate.product_name;
        List<String> dimensionParts = new List<String>();
        
        // Add billing frequency if present
        if (String.isNotBlank(rate.billing_frequency)) {
            dimensionParts.add(rate.billing_frequency);
        }
        
        // Add pricing group values if present
        if (rate.pricing_group_values != null && !rate.pricing_group_values.isEmpty()) {
            List<String> sortedKeys = new List<String>(rate.pricing_group_values.keySet());
            sortedKeys.sort();
            for (String key : sortedKeys) {
                String value = rate.pricing_group_values.get(key);
                if (String.isNotBlank(value)) {
                    dimensionParts.add(value);
                }
            }
        }
        
        // Combine base name with dimensions
        if (!dimensionParts.isEmpty()) {
            return baseName + ' - ' + String.join(dimensionParts, ', ');
        }
        
        return baseName;
    }

    // Helper method to determine Product Family based on rate type and billing frequency
    private static String determineProductFamily(MetronomeRate rate) {
        // Check rate type first
        if (rate.rate != null && String.isNotBlank(rate.rate.rate_type)) {
            if (rate.rate.rate_type == 'PERCENTAGE') {
                return 'COMPOSITE';
            } else if (rate.rate.rate_type == 'CUSTOM') {
                return 'CUSTOM';
            }
        }
        
        // Check billing frequency
        if (String.isNotBlank(rate.billing_frequency)) {
            return 'SUBSCRIPTION';
        }
        
        // Default to USAGE
        return 'USAGE';
    }

    // Helper method to add sync status to rates
    private static void addSyncStatusToRates(List<MetronomeRate> rates, String rateCardId) {
        if (rates == null || rates.isEmpty()) {
            return;
        }

        try {
            // Check if there's an existing price book for this rate card
            List<Pricebook2> existingPriceBooks = [
                SELECT Id, Name, Metronome_Rate_Card_Alias__c 
                FROM Pricebook2 
                WHERE Metronome_Rate_Card_Alias__c = :rateCardId 
                LIMIT 1
            ];

            if (existingPriceBooks.isEmpty()) {
                // No price book exists, all rates are not in sync
                for (MetronomeRate rate : rates) {
                    rate.isInSync = false;
                }
                return;
            }

            Pricebook2 priceBook = existingPriceBooks[0];
            
            // Get all price book entries for this price book
            List<PricebookEntry> priceBookEntries = [
                SELECT Id, Product2Id, Product2.ProductCode, UnitPrice
                FROM PricebookEntry 
                WHERE Pricebook2Id = :priceBook.Id AND IsActive = true
            ];

            // Create a map of product codes to price book entries for quick lookup
            Map<String, PricebookEntry> entriesByProductCode = new Map<String, PricebookEntry>();
            for (PricebookEntry entry : priceBookEntries) {
                entriesByProductCode.put(entry.Product2.ProductCode, entry);
            }

            // Check sync status for each rate
            for (MetronomeRate rate : rates) {
                if (rate.rate == null || rate.rate.price == null) {
                    rate.isInSync = false;
                    continue;
                }

                // Generate the same product identifier used in create/refresh methods
                String productIdentifier = rate.product_id;
                if (String.isNotBlank(rate.billing_frequency)) {
                    productIdentifier += '_' + rate.billing_frequency;
                }
                if (rate.pricing_group_values != null && !rate.pricing_group_values.isEmpty()) {
                    String keysHash = generatePricingGroupHash(rate.pricing_group_values);
                    productIdentifier += '_' + keysHash;
                }

                // Check if this product exists in the price book
                PricebookEntry matchingEntry = entriesByProductCode.get(productIdentifier);
                if (matchingEntry == null) {
                    rate.isInSync = false;
                    continue;
                }

                // Check if the price matches (convert Metronome price if needed)
                Decimal metronomePrice = convertMetronomePriceToSalesforcePrice(rate);

                // Compare prices (allow for small floating point differences)
                Decimal priceDifference = Math.abs(matchingEntry.UnitPrice - metronomePrice);
                rate.isInSync = (priceDifference < 0.01); // Consider in sync if difference is less than 1 cent
                
                // Debug logging for sync status
            }

        } catch (Exception e) {
            // If there's an error, mark all rates as not in sync
            for (MetronomeRate rate : rates) {
                rate.isInSync = false;
            }
        }
    }

    // Test method for refreshing price book without throwing AuraHandledException
    public static String testRefreshPriceBookFromMetronomeRates(String rateCardId) {
        try {
            return refreshPriceBookFromMetronomeRates(rateCardId);
        } catch (Exception e) {
            return 'ERROR: ' + e.getMessage();
        }
    }

    // Test method for creating price book without throwing AuraHandledException
    public static String testCreatePriceBookFromMetronomeRates(String rateCardId) {
        try {
            return createPriceBookFromMetronomeRates(rateCardId);
        } catch (Exception e) {
            return 'ERROR: ' + e.getMessage();
        }
    }

    // Test method for fetching rates with sync status without throwing AuraHandledException
    public static String testFetchMetronomeRatesWithSyncStatus(String rateCardId) {
        try {
            MetronomeRatesResponse response = fetchMetronomeRates(rateCardId, null);
            String result = 'Number of rates: ' + response.rates.size() + '\n';
            
            for (Integer i = 0; i < Math.min(3, response.rates.size()); i++) {
                MetronomeRate rate = response.rates[i];
                result += 'Rate ' + i + ':\n';
                result += '  Product ID: ' + rate.product_id + '\n';
                result += '  Billing Frequency: ' + rate.billing_frequency + '\n';
                result += '  Pricing Group Values: ' + rate.pricing_group_values + '\n';
                result += '  Is In Sync: ' + rate.isInSync + '\n';
                if (rate.rate != null) {
                    result += '  Price: ' + rate.rate.price + '\n';
                    result += '  Credit Type: ' + (rate.rate.credit_type != null ? rate.rate.credit_type.name : 'null') + '\n';
                } else {
                    result += '  Price: null\n';
                    result += '  Credit Type: null\n';
                }
            }
            
            return result;
        } catch (Exception e) {
            return 'Error: ' + e.getMessage();
        }
    }

    @AuraEnabled
    public static String deletePriceBookAndRelatedRecords(String rateCardId) {
        try {
            // Always use the rate card ID to find the existing price book
            String searchValue = rateCardId;
            
            // Find the existing price book
            List<Pricebook2> existingPriceBooks = [
                SELECT Id, Name, Metronome_Rate_Card_Alias__c
                FROM Pricebook2 
                WHERE Metronome_Rate_Card_Alias__c = :searchValue
                ORDER BY CreatedDate DESC
            ];
            
            if (existingPriceBooks.isEmpty()) {
                return 'No price book found for rate card: ' + rateCardId;
            }
            
            Pricebook2 priceBookToDelete = existingPriceBooks[0];
            
            // Get all price book entries for this price book
            List<PricebookEntry> priceBookEntries = [
                SELECT Id, Product2Id, Pricebook2Id
                FROM PricebookEntry 
                WHERE Pricebook2Id = :priceBookToDelete.Id
            ];
            
            // Get all unique product IDs from the price book entries
            Set<Id> productIds = new Set<Id>();
            for (PricebookEntry entry : priceBookEntries) {
                productIds.add(entry.Product2Id);
            }
            
            // Delete price book entries first
            if (!priceBookEntries.isEmpty()) {
                delete priceBookEntries;
            }
            
            // Delete the products (only if they were created by this price book)
            if (!productIds.isEmpty()) {
                // Get all products that were created for this specific rate card
                // We'll identify them by checking if their ProductCode contains the rate card ID
                // or if they have the specific pattern we use for Metronome products
                List<Product2> productsToDelete = [
                    SELECT Id, Name, ProductCode
                    FROM Product2 
                    WHERE Id IN :productIds
                    AND (
                        ProductCode LIKE :('%' + rateCardId + '%') OR
                        ProductCode LIKE '%_ANNUAL%' OR
                        ProductCode LIKE '%_MONTHLY%' OR
                        ProductCode LIKE '%_WEEKLY%' OR
                        ProductCode LIKE '%_DAILY%' OR
                        Description LIKE 'Metronome product:%'
                    )
                ];
                
                if (!productsToDelete.isEmpty()) {
                    delete productsToDelete;
                }
            }
            
            // Finally, delete the price book itself
            delete priceBookToDelete;
            
            return 'Successfully deleted price book "' + priceBookToDelete.Name + '" and all related records';
            
        } catch (Exception e) {
            throw new AuraHandledException('Error deleting price book: ' + e.getMessage());
        }
    }
    
    /**
     * Generate hash code for pricing_group_values with sorted keys to match JavaScript behavior
     * This ensures consistent product identifier generation between Apex and JavaScript
     */
    private static String generatePricingGroupHash(Map<String, Object> pricingGroupValues) {
        if (pricingGroupValues == null || pricingGroupValues.isEmpty()) {
            return null;
        }
        
        // Sort keys to match JavaScript behavior
        List<String> sortedKeys = new List<String>(pricingGroupValues.keySet());
        sortedKeys.sort();
        
        // Manually construct JSON string to exactly match JavaScript JSON.stringify() output
        // JavaScript produces: {"key1":"value1","key2":"value2"} (no spaces, compact format)
        List<String> jsonParts = new List<String>();
        for (String key : sortedKeys) {
            Object value = pricingGroupValues.get(key);
            String jsonKey = '"' + key + '"';
            String jsonValue;
            
            if (value == null) {
                jsonValue = 'null';
            } else if (value instanceof String) {
                // Escape quotes and backslashes in string values
                String strValue = (String)value;
                strValue = strValue.replace('\\', '\\\\');
                strValue = strValue.replace('"', '\\"');
                jsonValue = '"' + strValue + '"';
            } else if (value instanceof Boolean) {
                jsonValue = String.valueOf(value);
            } else if (value instanceof Decimal || value instanceof Integer || value instanceof Long || value instanceof Double) {
                jsonValue = String.valueOf(value);
            } else {
                // For other types, use JSON.serialize but remove quotes if it's a string
                String serialized = JSON.serialize(value);
                if (serialized.startsWith('"') && serialized.endsWith('"')) {
                    jsonValue = serialized;
                } else {
                    jsonValue = serialized;
                }
            }
            
            jsonParts.add(jsonKey + ':' + jsonValue);
        }
        
        String jsonString = '{' + String.join(jsonParts, ',') + '}';
        
        // Hash the JSON string
        Integer hash = jsonString.hashCode();
        String hashString = String.valueOf(hash);
        
        // Debug logging to compare with JavaScript
        System.debug('Apex generatePricingGroupHash - Sorted Keys: ' + sortedKeys + ' | JSON: ' + jsonString + ' | Hash: ' + hashString);
        
        return hashString;
    }
}
