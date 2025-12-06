public class OpportunityDataCollector {
    
    public class OpportunityData {
        // Account Information
        public String accountName;
        public String accountId;
        public String metronomeCustomerId;
        public String billingProviderName;
        public String billingProviderCustomerId;
        
        // Opportunity Information
        public String opportunityId;
        public String opportunityName;
        public String contractType;
        public Date contractStartDate;
        public Date contractEndDate;
        public Decimal globalDiscount;
        public List<String> discountProductIds;
        public Boolean isDiscountCommitSpecific;
        public String internalCustomerId;
        public List<OpportunityLineItemData> products;
        public List<CommitAccessScheduleData> commitAccessSchedules;
        
        // Price Book Information
        public String pricebookId;
        public String pricebookName;
        public String metronomeRateCardAlias;
    }
    
    public class OpportunityLineItemData {
        public String productId;
        public String productName;
        public String metronomeProductId;
        public String pricingGroupValues;
        public String productFamily;
        public String pricebookId;
        public String pricebookName;
        public Decimal unitPrice;
        public Decimal quantity;
        public Decimal totalPrice;
        public Decimal discount;
    }
    
    public class CommitAccessScheduleData {
        public String scheduleId;
        public String scheduleName;
        public Date startDate;
        public Date endDate;
        public Decimal commitAmount;
        public String frequency;
        public String applicableProducts; // From Applicable_Products__c field
    }
    
    public static OpportunityData collectOpportunityData(String opportunityId) {
        OpportunityData data = new OpportunityData();
        
        try {
            // Query Opportunity with all related data (matching Workato approach)
            List<Opportunity> opportunities = [
                SELECT Id, Name, AccountId, Account.Name, Account.Metronome_Customer_ID__c, 
                       Account.Internal_Customer_ID__c, Account.Billing_Provider_Customer_ID__c, 
                       Account.Billing_Provider_Name__c, Pricebook2Id, Commit_Start_Date__c, Commit_End_Date__c,
                       Discount_global__c, Product__c, Is_discount_commit_specific__c, Internal_Customer_ID__c,
                       (SELECT Id, Product2Id, Product2.Name, Product2.Metronome_Product_ID__c, 
                               Product2.Metronome_Pricing_Dimensions__c, Product2.Family, PricebookEntryId, 
                               PricebookEntry.Pricebook2Id, PricebookEntry.Pricebook2.Name, 
                               UnitPrice, Quantity, TotalPrice, Discount
                        FROM OpportunityLineItems)
                FROM Opportunity 
                WHERE Id = :opportunityId
                LIMIT 1
            ];
            
            if (opportunities.isEmpty()) {
                throw new CalloutException('Opportunity not found: ' + opportunityId);
            }
            
            Opportunity opp = opportunities[0];
            
            // Collect Account Information (matching Workato approach)
            data.accountName = opp.Account.Name;
            data.accountId = opp.AccountId;
            data.metronomeCustomerId = opp.Account.Metronome_Customer_ID__c;
            data.billingProviderName = opp.Account.Billing_Provider_Name__c;
            data.billingProviderCustomerId = opp.Account.Billing_Provider_Customer_ID__c;
            
            // Collect Opportunity Information
            data.opportunityId = opp.Id;
            data.opportunityName = opp.Name;
            // TODO: Add custom fields once they're deployed
            data.contractType = null;
            data.contractStartDate = opp.Commit_Start_Date__c;
            data.contractEndDate = opp.Commit_End_Date__c;
            // Collect custom field values
            data.globalDiscount = opp.Discount_global__c;
            
            // Handle checkbox field - use Boolean value directly
            data.isDiscountCommitSpecific = opp.Is_discount_commit_specific__c != null ? opp.Is_discount_commit_specific__c : false;
            
            // Collect internal customer ID
            data.internalCustomerId = opp.Internal_Customer_ID__c;
            
            // Parse discount product IDs from comma-separated string
            data.discountProductIds = new List<String>();
            if (String.isNotBlank(opp.Product__c)) {
                data.discountProductIds = opp.Product__c.split(',');
                // Trim whitespace from each ID
                for (Integer i = 0; i < data.discountProductIds.size(); i++) {
                    data.discountProductIds[i] = data.discountProductIds[i].trim();
                }
            }
            
            // Collect Product Information (matching Workato approach)
            data.products = new List<OpportunityLineItemData>();
            for (OpportunityLineItem oli : opp.OpportunityLineItems) {
                OpportunityLineItemData productData = new OpportunityLineItemData();
                productData.productId = oli.Product2Id;
                productData.productName = oli.Product2.Name;
                productData.metronomeProductId = oli.Product2.Metronome_Product_ID__c;
                productData.pricingGroupValues = oli.Product2.Metronome_Pricing_Dimensions__c;
                productData.productFamily = oli.Product2.Family;
                productData.pricebookId = oli.PricebookEntry.Pricebook2Id;
                productData.pricebookName = oli.PricebookEntry.Pricebook2.Name;
                productData.unitPrice = oli.UnitPrice;
                productData.quantity = oli.Quantity;
                productData.totalPrice = oli.TotalPrice;
                productData.discount = oli.Discount;
                data.products.add(productData);
            }
            
            // Collect Price Book Information (from Opportunity's Pricebook2Id)
            if (String.isNotBlank(opp.Pricebook2Id)) {
                data.pricebookId = opp.Pricebook2Id;
                
                // Query the price book to get the name and Metronome Rate Card Alias
                try {
                    List<Pricebook2> pricebooks = [
                        SELECT Id, Name, Metronome_Rate_Card_Alias__c 
                        FROM Pricebook2 
                        WHERE Id = :opp.Pricebook2Id 
                        LIMIT 1
                    ];
                    
                    if (!pricebooks.isEmpty()) {
                        data.pricebookName = pricebooks[0].Name;
                        if (String.isNotBlank(pricebooks[0].Metronome_Rate_Card_Alias__c)) {
                            data.metronomeRateCardAlias = pricebooks[0].Metronome_Rate_Card_Alias__c;
                        }
                    }
                } catch (Exception e) {
                }
            }
            
            // Collect Commit Access Schedule Information
            data.commitAccessSchedules = new List<CommitAccessScheduleData>();
            
            // Query Commit_Access_Schedule__c records related to this opportunity
            List<Commit_Access_Schedule__c> commitSchedules = [
                SELECT Id, Name, Commit_Starting_At__c, Commit_Ending_At__c, 
                       Commit_Amount__c, Applicable_Products__c
                FROM Commit_Access_Schedule__c 
                WHERE Opportunity__c = :opportunityId
            ];
            
            for (Commit_Access_Schedule__c schedule : commitSchedules) {
                CommitAccessScheduleData scheduleData = new CommitAccessScheduleData();
                scheduleData.scheduleId = schedule.Id;
                scheduleData.scheduleName = schedule.Name;
                scheduleData.startDate = schedule.Commit_Starting_At__c;
                scheduleData.endDate = schedule.Commit_Ending_At__c;
                scheduleData.commitAmount = schedule.Commit_Amount__c;
                scheduleData.applicableProducts = schedule.Applicable_Products__c;
                // Note: Frequency field is not available in the screenshot, so we'll use a default
                scheduleData.frequency = 'MONTHLY'; // Default value
                
                data.commitAccessSchedules.add(scheduleData);
            }
            
            
            
        } catch (Exception e) {
            throw new CalloutException('Error collecting opportunity data: ' + e.getMessage());
        }
        
        return data;
    }
    
    // Helper method to validate required fields
    public static List<String> validateOpportunityData(OpportunityData data) {
        List<String> errors = new List<String>();
        
        if (String.isBlank(data.accountId)) {
            errors.add('Account ID is required');
        }
        
        if (String.isBlank(data.opportunityName)) {
            errors.add('Opportunity name is required');
        }
        
        if (data.contractStartDate == null) {
            errors.add('Contract start date is required');
        }
        
        if (data.contractEndDate == null) {
            errors.add('Contract end date is required');
        }
        
        // Products are optional - we can create contracts without products if we have a rate card
        // if (data.products == null || data.products.isEmpty()) {
        //     errors.add('At least one product is required');
        // }
        
        // If no products, we need a rate card to create a contract
        if ( String.isBlank(data.metronomeRateCardAlias) ) {
            errors.add('Either products or a Metronome rate card alias is required');
        }
        
        return errors;
    }
}
