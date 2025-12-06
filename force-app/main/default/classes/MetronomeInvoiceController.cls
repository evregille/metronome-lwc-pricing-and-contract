/**
 * @description Apex controller for handling Metronome invoice API calls
 * @author Your Name
 * @date 2024
 */
public with sharing class MetronomeInvoiceController {
    
    /**
     * @description Response wrapper for invoice API calls
     */
    public class InvoiceResponse {
        @AuraEnabled public Boolean success { get; set; }
        @AuraEnabled public String message { get; set; }
        @AuraEnabled public List<InvoiceData> data { get; set; }
        @AuraEnabled public String nextPage { get; set; }
        
        public InvoiceResponse() {
            this.success = false;
            this.data = new List<InvoiceData>();
        }
    }
    
    /**
     * @description Invoice data structure matching Metronome API response
     */
    public class InvoiceData {
        @AuraEnabled public String id { get; set; }
        @AuraEnabled public String customer_id { get; set; }
        @AuraEnabled public String type { get; set; }
        @AuraEnabled public String start_timestamp { get; set; }
        @AuraEnabled public String end_timestamp { get; set; }
        @AuraEnabled public CreditType credit_type { get; set; }
        @AuraEnabled public String contract_id { get; set; }
        @AuraEnabled public List<LineItem> line_items { get; set; }
        @AuraEnabled public Decimal total { get; set; }
        @AuraEnabled public String status { get; set; }
        
        public InvoiceData() {
            this.line_items = new List<LineItem>();
        }
    }
    
    /**
     * @description Credit type structure
     */
    public class CreditType {
        @AuraEnabled public String id { get; set; }
        @AuraEnabled public String name { get; set; }
    }
    
    /**
     * @description Line item structure
     */
    public class LineItem {
        @AuraEnabled public CreditType credit_type { get; set; }
        @AuraEnabled public String name { get; set; }
        @AuraEnabled public String type { get; set; }
        @AuraEnabled public Decimal quantity { get; set; }
        @AuraEnabled public Decimal unit_price { get; set; }
        @AuraEnabled public Decimal total { get; set; }
        @AuraEnabled public String product_id { get; set; }
    }
    
    /**
     * @description Main method to fetch invoices from Metronome API
     * @param customerId The Metronome customer ID
     * @param apiKey The Metronome API key
     * @return InvoiceResponse containing the invoice data
     */
    @AuraEnabled(cacheable=false)
    public static InvoiceResponse getMetronomeInvoices(String customerId, String apiKey) {
        InvoiceResponse response = new InvoiceResponse();
        
        try {
            // Validate inputs
            if (String.isBlank(customerId) || String.isBlank(apiKey)) {
                response.message = 'Customer ID and API Key are required';
                return response;
            }
            
            // Make API call to Metronome
            String endpoint = 'https://api.metronome.com/v1/customers/' + customerId + '/invoices';
            
            HttpRequest request = new HttpRequest();
            request.setEndpoint(endpoint);
            request.setMethod('GET');
            request.setHeader('Authorization', 'Bearer ' + apiKey);
            request.setHeader('Content-Type', 'application/json');
            request.setTimeout(30000); // 30 second timeout
            
            Http http = new Http();
            HttpResponse httpResponse = http.send(request);
            
            
            if (httpResponse.getStatusCode() == 200) {
                // Parse the response
                Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(httpResponse.getBody());
                
                // Extract data array
                List<Object> dataArray = (List<Object>) responseMap.get('data');
                if (dataArray != null) {
                    response.data = parseInvoiceData(dataArray);
                }
                
                // Extract next page token if available
                response.nextPage = (String) responseMap.get('next_page');
                
                response.success = true;
                response.message = 'Successfully retrieved ' + response.data.size() + ' invoices';
                
            } else if (httpResponse.getStatusCode() == 401) {
                response.message = 'Invalid API key. Please check your credentials.';
            } else if (httpResponse.getStatusCode() == 404) {
                response.message = 'Customer not found. Please check your Customer ID.';
            } else if (httpResponse.getStatusCode() == 403) {
                response.message = 'Access forbidden. Please check your API key permissions.';
            } else {
                response.message = 'API request failed with status: ' + httpResponse.getStatusCode() + 
                                 '. Response: ' + httpResponse.getBody();
            }
            
        } catch (Exception e) {
            response.message = 'An error occurred while fetching invoices: ' + e.getMessage();
        }
        
        return response;
    }
    
    /**
     * @description Parse the invoice data from the API response
     * @param dataArray List of invoice objects from API
     * @return List of InvoiceData objects
     */
    private static List<InvoiceData> parseInvoiceData(List<Object> dataArray) {
        List<InvoiceData> invoices = new List<InvoiceData>();
        
        for (Object item : dataArray) {
            Map<String, Object> invoiceMap = (Map<String, Object>) item;
            InvoiceData invoice = new InvoiceData();
            
            // Parse basic invoice fields
            invoice.id = (String) invoiceMap.get('id');
            invoice.customer_id = (String) invoiceMap.get('customer_id');
            invoice.type = (String) invoiceMap.get('type');
            invoice.start_timestamp = (String) invoiceMap.get('start_timestamp');
            invoice.end_timestamp = (String) invoiceMap.get('end_timestamp');
            invoice.contract_id = (String) invoiceMap.get('contract_id');
            invoice.status = (String) invoiceMap.get('status');
            
            // Parse total amount
            Object totalObj = invoiceMap.get('total');
            if (totalObj != null) {
                if (totalObj instanceof Decimal) {
                    invoice.total = (Decimal) totalObj;
                } else if (totalObj instanceof Integer) {
                    invoice.total = Decimal.valueOf((Integer) totalObj);
                } else if (totalObj instanceof String) {
                    invoice.total = Decimal.valueOf((String) totalObj);
                }
            }
            
            // Parse credit type
            Map<String, Object> creditTypeMap = (Map<String, Object>) invoiceMap.get('credit_type');
            if (creditTypeMap != null) {
                invoice.credit_type = new CreditType();
                invoice.credit_type.id = (String) creditTypeMap.get('id');
                invoice.credit_type.name = (String) creditTypeMap.get('name');
            }
            
            // Parse line items
            List<Object> lineItemsArray = (List<Object>) invoiceMap.get('line_items');
            if (lineItemsArray != null) {
                invoice.line_items = parseLineItems(lineItemsArray);
            }
            
            invoices.add(invoice);
        }
        
        return invoices;
    }
    
    /**
     * @description Parse line items from the invoice data
     * @param lineItemsArray List of line item objects
     * @return List of LineItem objects
     */
    private static List<LineItem> parseLineItems(List<Object> lineItemsArray) {
        List<LineItem> lineItems = new List<LineItem>();
        
        for (Object item : lineItemsArray) {
            Map<String, Object> lineItemMap = (Map<String, Object>) item;
            LineItem lineItem = new LineItem();
            
            lineItem.name = (String) lineItemMap.get('name');
            lineItem.type = (String) lineItemMap.get('type');
            lineItem.product_id = (String) lineItemMap.get('product_id');
            
            // Parse quantity
            Object quantityObj = lineItemMap.get('quantity');
            if (quantityObj != null) {
                if (quantityObj instanceof Decimal) {
                    lineItem.quantity = (Decimal) quantityObj;
                } else if (quantityObj instanceof Integer) {
                    lineItem.quantity = Decimal.valueOf((Integer) quantityObj);
                } else if (quantityObj instanceof String) {
                    lineItem.quantity = Decimal.valueOf((String) quantityObj);
                }
            }
            
            // Parse total first (needed for unit_price calculation)
            Object totalObj = lineItemMap.get('total');
            if (totalObj != null) {
                if (totalObj instanceof Decimal) {
                    lineItem.total = (Decimal) totalObj;
                } else if (totalObj instanceof Integer) {
                    lineItem.total = Decimal.valueOf((Integer) totalObj);
                } else if (totalObj instanceof String) {
                    lineItem.total = Decimal.valueOf((String) totalObj);
                }
            }
            
            // Parse unit_price
            Object unitPriceObj = lineItemMap.get('unit_price');
            if (unitPriceObj != null) {
                if (unitPriceObj instanceof Decimal) {
                    lineItem.unit_price = (Decimal) unitPriceObj;
                } else if (unitPriceObj instanceof Integer) {
                    lineItem.unit_price = Decimal.valueOf((Integer) unitPriceObj);
                } else if (unitPriceObj instanceof String) {
                    lineItem.unit_price = Decimal.valueOf((String) unitPriceObj);
                }
            } else {
                // Calculate unit_price from total/quantity if not provided
                if (lineItem.total != null && lineItem.quantity != null && lineItem.quantity > 0) {
                    lineItem.unit_price = lineItem.total / lineItem.quantity;
                }
            }
            
            // Parse credit type for line item
            Map<String, Object> creditTypeMap = (Map<String, Object>) lineItemMap.get('credit_type');
            if (creditTypeMap != null) {
                lineItem.credit_type = new CreditType();
                lineItem.credit_type.id = (String) creditTypeMap.get('id');
                lineItem.credit_type.name = (String) creditTypeMap.get('name');
            }
            
            lineItems.add(lineItem);
        }
        
        return lineItems;
    }
    
    /**
     * @description Test method to validate the controller functionality
     */
    @AuraEnabled(cacheable=false)
    public static String testConnection(String customerId, String apiKey) {
        try {
            InvoiceResponse response = getMetronomeInvoices(customerId, apiKey);
            if (response.success) {
                return 'Connection successful. Found ' + response.data.size() + ' invoices.';
            } else {
                return 'Connection failed: ' + response.message;
            }
        } catch (Exception e) {
            return 'Test failed: ' + e.getMessage();
        }
    }
    
    /**
     * @description Customer balance data structure
     */
    public class CustomerBalance {
        @AuraEnabled public String id { get; set; }
        @AuraEnabled public String type { get; set; }
        @AuraEnabled public String name { get; set; }
        @AuraEnabled public Decimal totalAmount { get; set; } // Total amount in cents
        @AuraEnabled public Decimal usedAmount { get; set; } // Used amount in cents
        @AuraEnabled public Decimal remainingAmount { get; set; } // Remaining amount in cents
        @AuraEnabled public Decimal percentageUsed { get; set; } // Percentage used (0-100)
        @AuraEnabled public ProductInfo product { get; set; }
        @AuraEnabled public String startDate { get; set; } // Start date in ISO format
        @AuraEnabled public String endDate { get; set; } // End date in ISO format
        @AuraEnabled public String currencyName { get; set; } // Currency name from access_schedule.credit_type.name
        
        public CustomerBalance() {
            this.totalAmount = 0;
            this.usedAmount = 0;
            this.remainingAmount = 0;
            this.percentageUsed = 0;
        }
    }
    
    /**
     * @description Product info structure for balances
     */
    public class ProductInfo {
        @AuraEnabled public String id { get; set; }
        @AuraEnabled public String name { get; set; }
    }
    
    /**
     * @description Response wrapper for customer balance API calls
     */
    public class CustomerBalanceResponse {
        @AuraEnabled public Boolean success { get; set; }
        @AuraEnabled public String message { get; set; }
        @AuraEnabled public List<CustomerBalance> data { get; set; }
        
        public CustomerBalanceResponse() {
            this.success = false;
            this.data = new List<CustomerBalance>();
        }
    }
    
    /**
     * @description Get customer balances from Metronome API
     * @param customerId The Metronome customer ID
     * @param contractId The Metronome contract ID (optional)
     * @param apiKey The Metronome API key
     * @return CustomerBalanceResponse containing the balance data
     */
    @AuraEnabled(cacheable=false)
    public static CustomerBalanceResponse getCustomerBalances(String customerId, String contractId, String apiKey) {
        CustomerBalanceResponse response = new CustomerBalanceResponse();
        
        try {
            // Validate inputs
            if (String.isBlank(customerId) || String.isBlank(apiKey)) {
                response.message = 'Customer ID and API Key are required';
                return response;
            }
            
            // Make API call to Metronome
            String endpoint = 'https://api.metronome.com/v1/contracts/customerBalances/list';
            
            HttpRequest request = new HttpRequest();
            request.setEndpoint(endpoint);
            request.setMethod('POST');
            request.setHeader('Authorization', 'Bearer ' + apiKey);
            request.setHeader('Content-Type', 'application/json');
            request.setTimeout(30000); // 30 second timeout
            
            // Build request body
            Map<String, Object> requestBody = new Map<String, Object>();
            requestBody.put('customer_id', customerId);
            requestBody.put('include_balance', true);
            // Set covering_date to current date UTC midnight
            Datetime now = Datetime.now();
            Datetime todayUTC = Datetime.newInstanceGmt(now.yearGmt(), now.monthGmt(), now.dayGmt(), 0, 0, 0);
            requestBody.put('covering_date', todayUTC.formatGmt('yyyy-MM-dd\'T\'HH:mm:ss\'Z\''));
            if (String.isNotBlank(contractId)) {
                requestBody.put('id', contractId);
            }
            
            request.setBody(JSON.serialize(requestBody));
            
            Http http = new Http();
            HttpResponse httpResponse = http.send(request);
            
            
            if (httpResponse.getStatusCode() == 200) {
                // Parse the response
                Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(httpResponse.getBody());
                
                // Extract data array
                List<Object> dataArray = (List<Object>) responseMap.get('data');
                if (dataArray != null) {
                    response.data = parseCustomerBalances(dataArray);
                }
                
                response.success = true;
                response.message = 'Successfully retrieved ' + response.data.size() + ' balances';
                
            } else if (httpResponse.getStatusCode() == 401) {
                response.message = 'Invalid API key. Please check your credentials.';
            } else if (httpResponse.getStatusCode() == 404) {
                response.message = 'Customer or contract not found.';
            } else if (httpResponse.getStatusCode() == 403) {
                response.message = 'Access forbidden. Please check your API key permissions.';
            } else {
                response.message = 'API request failed with status: ' + httpResponse.getStatusCode() + 
                                 '. Response: ' + httpResponse.getBody();
            }
            
        } catch (Exception e) {
            response.message = 'An error occurred while fetching balances: ' + e.getMessage();
        }
        
        return response;
    }
    
    /**
     * @description Parse customer balance data from API response
     * @param dataArray List of balance objects from API
     * @return List of CustomerBalance objects
     */
    private static List<CustomerBalance> parseCustomerBalances(List<Object> dataArray) {
        List<CustomerBalance> balances = new List<CustomerBalance>();
        
        for (Object item : dataArray) {
            Map<String, Object> balanceMap = (Map<String, Object>) item;
            CustomerBalance balance = new CustomerBalance();
            
            // Parse basic fields
            balance.id = (String) balanceMap.get('id');
            balance.type = (String) balanceMap.get('type');
            balance.name = (String) balanceMap.get('name');
            
            // Parse product info
            Map<String, Object> productMap = (Map<String, Object>) balanceMap.get('product');
            if (productMap != null) {
                balance.product = new ProductInfo();
                balance.product.id = (String) productMap.get('id');
                balance.product.name = (String) productMap.get('name');
            }
            
            // Calculate total amount from access_schedule (sum of schedule_items.amount) and extract dates
            // Amounts are in cents, so we'll keep them in cents for consistency with formatAmount
            Map<String, Object> accessSchedule = (Map<String, Object>) balanceMap.get('access_schedule');
            if (accessSchedule != null) {
                // Extract credit_type.name for currency
                Map<String, Object> creditTypeMap = (Map<String, Object>) accessSchedule.get('credit_type');
                if (creditTypeMap != null) {
                    balance.currencyName = (String) creditTypeMap.get('name');
                }
                
                List<Object> scheduleItems = (List<Object>) accessSchedule.get('schedule_items');
                if (scheduleItems != null && !scheduleItems.isEmpty()) {
                    Decimal totalAmountCents = 0;
                    String earliestStartDate = null;
                    String latestEndDate = null;
                    
                    for (Object scheduleItem : scheduleItems) {
                        Map<String, Object> itemMap = (Map<String, Object>) scheduleItem;
                        
                        // Calculate amount (in cents)
                        Object amountObj = itemMap.get('amount');
                        if (amountObj != null) {
                            Decimal amount = 0;
                            if (amountObj instanceof Decimal) {
                                amount = (Decimal) amountObj;
                            } else if (amountObj instanceof Integer) {
                                amount = Decimal.valueOf((Integer) amountObj);
                            } else if (amountObj instanceof String) {
                                amount = Decimal.valueOf((String) amountObj);
                            }
                            totalAmountCents += amount;
                        }
                        
                        // Extract dates
                        String startingAt = (String) itemMap.get('starting_at');
                        String endingBefore = (String) itemMap.get('ending_before');
                        
                        if (startingAt != null) {
                            if (earliestStartDate == null || startingAt < earliestStartDate) {
                                earliestStartDate = startingAt;
                            }
                        }
                        
                        if (endingBefore != null) {
                            if (latestEndDate == null || endingBefore > latestEndDate) {
                                latestEndDate = endingBefore;
                            }
                        }
                    }
                    
                    // Store total amount in cents (formatAmount will divide by 100 for display)
                    balance.totalAmount = totalAmountCents;
                    balance.startDate = earliestStartDate;
                    balance.endDate = latestEndDate;
                }
            }
            
            // Get remaining amount from balance field (in cents, divide by 100 as per user requirement)
            // User specified: "balance parameter... (cents, so divide by 100)"
            // We'll divide by 100 to convert from cents to USD for storage
            Object balanceObj = balanceMap.get('balance');
            Decimal remainingAmountUSD = 0;
            if (balanceObj != null) {
                Decimal balanceAmountCents = 0;
                if (balanceObj instanceof Decimal) {
                    balanceAmountCents = (Decimal) balanceObj;
                } else if (balanceObj instanceof Integer) {
                    balanceAmountCents = Decimal.valueOf((Integer) balanceObj);
                } else if (balanceObj instanceof String) {
                    balanceAmountCents = Decimal.valueOf((String) balanceObj);
                }
                // Divide by 100 as per user requirement (convert from cents to USD)
                remainingAmountUSD = balanceAmountCents / 100;
            }
            // Store in USD (user requested divide by 100)
            // Note: JavaScript will need to multiply by 100 before calling formatAmount
            balance.remainingAmount = remainingAmountUSD;
            
            // Calculate used amount
            // totalAmount is in cents, remainingAmount is in USD (after dividing by 100)
            // Convert remainingAmount back to cents for calculation
            if (balance.totalAmount != null && balance.totalAmount > 0) {
                Decimal remainingAmountCents = remainingAmountUSD * 100;
                balance.usedAmount = balance.totalAmount - remainingAmountCents;
                if (balance.usedAmount < 0) {
                    balance.usedAmount = 0;
                }
            } else {
                balance.usedAmount = 0;
            }
            
            // Calculate percentage used (cap at 100%)
            if (balance.totalAmount > 0) {
                balance.percentageUsed = (balance.usedAmount / balance.totalAmount) * 100;
                if (balance.percentageUsed > 100) {
                    balance.percentageUsed = 100;
                }
            } else {
                balance.percentageUsed = 0;
            }
            
            balances.add(balance);
        }
        
        // Filter out expired balances
        List<CustomerBalance> activeBalances = new List<CustomerBalance>();
        DateTime now = DateTime.now();
        
        for (CustomerBalance balance : balances) {
            // Skip if end date is missing or if it's in the future
            if (String.isBlank(balance.endDate)) {
                // If no end date, include it (assume it's active)
                activeBalances.add(balance);
            } else {
                try {
                    // Parse ISO 8601 date string (format: yyyy-MM-dd'T'HH:mm:ss.SSS'Z' or yyyy-MM-dd'T'HH:mm:ss'Z')
                    String dateStr = balance.endDate;
                    // Remove milliseconds if present (everything between '.' and 'Z')
                    if (dateStr.contains('.') && dateStr.contains('Z')) {
                        Integer dotIndex = dateStr.indexOf('.');
                        Integer zIndex = dateStr.indexOf('Z');
                        dateStr = dateStr.substring(0, dotIndex) + dateStr.substring(zIndex);
                    }
                    // Replace 'T' with space and remove 'Z'
                    dateStr = dateStr.replace('T', ' ').replace('Z', '').trim();
                    // Take first 19 characters (yyyy-MM-dd HH:mm:ss)
                    if (dateStr.length() > 19) {
                        dateStr = dateStr.substring(0, 19);
                    }
                    DateTime endDateTime = DateTime.valueOf(dateStr);
                    // Only include if end date is in the future (or today)
                    if (endDateTime >= now) {
                        activeBalances.add(balance);
                    }
                } catch (Exception e) {
                    // If date parsing fails, include the balance to be safe
                    activeBalances.add(balance);
                }
            }
        }
        
        return activeBalances;
    }
    
    /**
     * @description Subscription data structure
     */
    public class SubscriptionData {
        @AuraEnabled public String id { get; set; }
        @AuraEnabled public SubscriptionRate subscription_rate { get; set; }
        @AuraEnabled public Decimal quantity { get; set; }
        @AuraEnabled public String productName { get; set; }
        
        public SubscriptionData() {
            this.quantity = 0;
        }
    }
    
    /**
     * @description Subscription rate structure
     */
    public class SubscriptionRate {
        @AuraEnabled public String billing_frequency { get; set; }
        @AuraEnabled public ProductInfo product { get; set; }
    }
    
    /**
     * @description Response wrapper for contract API calls
     */
    public class ContractResponse {
        @AuraEnabled public Boolean success { get; set; }
        @AuraEnabled public String message { get; set; }
        @AuraEnabled public List<SubscriptionData> subscriptions { get; set; }
        
        public ContractResponse() {
            this.success = false;
            this.subscriptions = new List<SubscriptionData>();
        }
    }
    
    /**
     * @description Get contract with subscriptions from Metronome API
     * @param customerId The Metronome customer ID
     * @param contractId The Metronome contract ID
     * @param apiKey The Metronome API key
     * @return ContractResponse containing the subscriptions data
     */
    @AuraEnabled(cacheable=false)
    public static ContractResponse getContractSubscriptions(String customerId, String contractId, String apiKey) {
        ContractResponse response = new ContractResponse();
        
        try {
            // Validate inputs
            if (String.isBlank(customerId) || String.isBlank(contractId) || String.isBlank(apiKey)) {
                response.message = 'Customer ID, Contract ID, and API Key are required';
                return response;
            }
            
            // Make API call to Metronome
            String endpoint = 'https://api.metronome.com/v2/contracts/get';
            
            HttpRequest request = new HttpRequest();
            request.setEndpoint(endpoint);
            request.setMethod('POST');
            request.setHeader('Authorization', 'Bearer ' + apiKey);
            request.setHeader('Content-Type', 'application/json');
            request.setTimeout(30000); // 30 second timeout
            
            // Build request body
            Map<String, Object> requestBody = new Map<String, Object>();
            requestBody.put('customer_id', customerId);
            requestBody.put('contract_id', contractId);
            
            request.setBody(JSON.serialize(requestBody));
            
            Http http = new Http();
            HttpResponse httpResponse = http.send(request);
            
            if (httpResponse.getStatusCode() == 200) {
                // Parse the response
                Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(httpResponse.getBody());
                
                // Debug: Log the response structure
                System.debug('Contract API Response: ' + JSON.serialize(responseMap));
                
                // Extract subscriptions array - check both 'subscriptions' and 'data.subscriptions'
                List<Object> subscriptionsArray = null;
                if (responseMap.containsKey('subscriptions')) {
                    subscriptionsArray = (List<Object>) responseMap.get('subscriptions');
                } else if (responseMap.containsKey('data')) {
                    Map<String, Object> dataMap = (Map<String, Object>) responseMap.get('data');
                    if (dataMap != null && dataMap.containsKey('subscriptions')) {
                        subscriptionsArray = (List<Object>) dataMap.get('subscriptions');
                    }
                }
                
                System.debug('Subscriptions array found: ' + (subscriptionsArray != null ? subscriptionsArray.size() : 0));
                
                if (subscriptionsArray != null) {
                    response.subscriptions = parseSubscriptions(subscriptionsArray);
                    System.debug('Parsed subscriptions: ' + response.subscriptions.size());
                } else {
                    System.debug('No subscriptions array found in response');
                }
                
                response.success = true;
                response.message = 'Successfully retrieved ' + response.subscriptions.size() + ' subscriptions';
                
            } else if (httpResponse.getStatusCode() == 401) {
                response.message = 'Invalid API key. Please check your credentials.';
            } else if (httpResponse.getStatusCode() == 404) {
                response.message = 'Contract not found. Please check your Contract ID.';
            } else if (httpResponse.getStatusCode() == 403) {
                response.message = 'Access forbidden. Please check your API key permissions.';
            } else {
                response.message = 'API request failed with status: ' + httpResponse.getStatusCode() + 
                                 '. Response: ' + httpResponse.getBody();
            }
            
        } catch (Exception e) {
            response.message = 'An error occurred while fetching contract subscriptions: ' + e.getMessage();
        }
        
        return response;
    }
    
    /**
     * @description Parse subscriptions from API response
     * @param subscriptionsArray List of subscription objects from API
     * @return List of SubscriptionData objects
     */
    private static List<SubscriptionData> parseSubscriptions(List<Object> subscriptionsArray) {
        List<SubscriptionData> subscriptions = new List<SubscriptionData>();
        DateTime now = DateTime.now();
        
        for (Object item : subscriptionsArray) {
            Map<String, Object> subscriptionMap = (Map<String, Object>) item;
            SubscriptionData subscription = new SubscriptionData();
            
            // Debug: Log subscription structure
            System.debug('Parsing subscription: ' + JSON.serialize(subscriptionMap));
            
            // Parse subscription ID
            subscription.id = (String) subscriptionMap.get('id');
            
            // Parse subscription_rate
            Map<String, Object> subscriptionRateMap = (Map<String, Object>) subscriptionMap.get('subscription_rate');
            if (subscriptionRateMap != null) {
                subscription.subscription_rate = new SubscriptionRate();
                subscription.subscription_rate.billing_frequency = (String) subscriptionRateMap.get('billing_frequency');
                
                // Parse product
                Map<String, Object> productMap = (Map<String, Object>) subscriptionRateMap.get('product');
                if (productMap != null) {
                    subscription.subscription_rate.product = new ProductInfo();
                    subscription.subscription_rate.product.id = (String) productMap.get('id');
                    subscription.subscription_rate.product.name = (String) productMap.get('name');
                    subscription.productName = subscription.subscription_rate.product.name;
                } else {
                    // If no product in subscription_rate, try to get product directly from subscription
                    productMap = (Map<String, Object>) subscriptionMap.get('product');
                    if (productMap != null) {
                        if (subscription.subscription_rate.product == null) {
                            subscription.subscription_rate.product = new ProductInfo();
                        }
                        subscription.subscription_rate.product.id = (String) productMap.get('id');
                        subscription.subscription_rate.product.name = (String) productMap.get('name');
                        subscription.productName = subscription.subscription_rate.product.name;
                    }
                }
            } else {
                // If no subscription_rate, try to get product directly from subscription
                Map<String, Object> productMap = (Map<String, Object>) subscriptionMap.get('product');
                if (productMap != null) {
                    subscription.subscription_rate = new SubscriptionRate();
                    subscription.subscription_rate.product = new ProductInfo();
                    subscription.subscription_rate.product.id = (String) productMap.get('id');
                    subscription.subscription_rate.product.name = (String) productMap.get('name');
                    subscription.productName = subscription.subscription_rate.product.name;
                }
            }
            
            // If still no productName, use a default or skip this subscription
            if (String.isBlank(subscription.productName)) {
                System.debug('Warning: Subscription ' + subscription.id + ' has no product name, using default');
                subscription.productName = 'Unknown Product';
            }
            
            // Parse quantity_schedule and get current quantity based on date
            List<Object> quantityScheduleArray = (List<Object>) subscriptionMap.get('quantity_schedule');
            if (quantityScheduleArray != null && !quantityScheduleArray.isEmpty()) {
                // Find the quantity entry that is active based on current date
                Decimal currentQuantity = 0;
                DateTime mostRecentStartDateTime = null;
                
                for (Object qtyItem : quantityScheduleArray) {
                    Map<String, Object> qtyMap = (Map<String, Object>) qtyItem;
                    String startingAt = (String) qtyMap.get('starting_at');
                    
                    if (String.isNotBlank(startingAt)) {
                        try {
                            // Parse ISO 8601 date string
                            String dateStr = startingAt;
                            // Handle timezone offset format (e.g., +00:00)
                            if (dateStr.contains('+')) {
                                dateStr = dateStr.substring(0, dateStr.indexOf('+'));
                            } else if (dateStr.contains('Z')) {
                                dateStr = dateStr.replace('Z', '');
                            }
                            // Remove milliseconds if present
                            if (dateStr.contains('.')) {
                                dateStr = dateStr.substring(0, dateStr.indexOf('.'));
                            }
                            // Replace 'T' with space
                            dateStr = dateStr.replace('T', ' ');
                            
                            DateTime startDateTime = DateTime.valueOf(dateStr);
                            
                            // If this start date is in the past or today, and it's more recent than the previous one
                            if (startDateTime <= now) {
                                if (mostRecentStartDateTime == null || startDateTime > mostRecentStartDateTime) {
                                    mostRecentStartDateTime = startDateTime;
                                    Object quantityObj = qtyMap.get('quantity');
                                    if (quantityObj != null) {
                                        if (quantityObj instanceof Decimal) {
                                            currentQuantity = (Decimal) quantityObj;
                                        } else if (quantityObj instanceof Integer) {
                                            currentQuantity = Decimal.valueOf((Integer) quantityObj);
                                        } else if (quantityObj instanceof String) {
                                            currentQuantity = Decimal.valueOf((String) quantityObj);
                                        }
                                    }
                                }
                            }
                        } catch (Exception e) {
                            // If date parsing fails, skip this entry
                        }
                    }
                }
                
                // If no past date found, use the first entry
                if (currentQuantity == 0 && !quantityScheduleArray.isEmpty()) {
                    Map<String, Object> firstQtyMap = (Map<String, Object>) quantityScheduleArray[0];
                    Object quantityObj = firstQtyMap.get('quantity');
                    if (quantityObj != null) {
                        if (quantityObj instanceof Decimal) {
                            currentQuantity = (Decimal) quantityObj;
                        } else if (quantityObj instanceof Integer) {
                            currentQuantity = Decimal.valueOf((Integer) quantityObj);
                        } else if (quantityObj instanceof String) {
                            currentQuantity = Decimal.valueOf((String) quantityObj);
                        }
                    }
                }
                
                subscription.quantity = currentQuantity;
            } else {
                // If no quantity_schedule, try to get quantity directly from subscription
                Object quantityObj = subscriptionMap.get('quantity');
                if (quantityObj != null) {
                    if (quantityObj instanceof Decimal) {
                        subscription.quantity = (Decimal) quantityObj;
                    } else if (quantityObj instanceof Integer) {
                        subscription.quantity = Decimal.valueOf((Integer) quantityObj);
                    } else if (quantityObj instanceof String) {
                        subscription.quantity = Decimal.valueOf((String) quantityObj);
                    }
                } else {
                    // Try initial_quantity
                    Object initialQuantityObj = subscriptionMap.get('initial_quantity');
                    if (initialQuantityObj != null) {
                        if (initialQuantityObj instanceof Decimal) {
                            subscription.quantity = (Decimal) initialQuantityObj;
                        } else if (initialQuantityObj instanceof Integer) {
                            subscription.quantity = Decimal.valueOf((Integer) initialQuantityObj);
                        } else if (initialQuantityObj instanceof String) {
                            subscription.quantity = Decimal.valueOf((String) initialQuantityObj);
                        }
                    }
                }
            }
            
            // Only add subscription if it has at least an ID and productName
            if (String.isNotBlank(subscription.id) && String.isNotBlank(subscription.productName)) {
                System.debug('Adding subscription: ' + subscription.id + ', product: ' + subscription.productName + ', quantity: ' + subscription.quantity);
            subscriptions.add(subscription);
            } else {
                System.debug('Skipping subscription - missing required fields. ID: ' + subscription.id + ', productName: ' + subscription.productName);
            }
        }
        
        System.debug('Total subscriptions parsed: ' + subscriptions.size());
        return subscriptions;
    }
}
