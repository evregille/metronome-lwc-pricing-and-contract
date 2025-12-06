// Wrapper class for individual rates
public class MetronomeRate {
    @AuraEnabled public String product_id { get; set; }
    @AuraEnabled public String product_name { get; set; }
    @AuraEnabled public String starting_at { get; set; }
    @AuraEnabled public Boolean entitled { get; set; }
    @AuraEnabled public List<String> product_tags { get; set; }
    @AuraEnabled public String billing_frequency { get; set; }
    @AuraEnabled public String product_type { get; set; }
    @AuraEnabled public MetronomeRateDetails rate { get; set; }
    @AuraEnabled public Map<String, String> pricing_group_values { get; set; }
    @AuraEnabled public Boolean isInSync { get; set; }
    
    public MetronomeRate() {
        this.product_tags = new List<String>();
        this.pricing_group_values = new Map<String, String>();
        this.isInSync = false;
    }
}
