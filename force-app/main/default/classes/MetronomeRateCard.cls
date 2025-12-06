// Wrapper class for individual rate cards
public class MetronomeRateCard {
    @AuraEnabled public String id { get; set; }
    @AuraEnabled public String name { get; set; }
    @AuraEnabled public String description { get; set; }
    @AuraEnabled public MetronomeCreditType fiat_credit_type { get; set; }
    @AuraEnabled public String created_at { get; set; }
    @AuraEnabled public String created_by { get; set; }
    @AuraEnabled public List<MetronomeAlias> aliases { get; set; }
    @AuraEnabled public Map<String, Object> custom_fields { get; set; } // Map to handle custom fields
    @AuraEnabled public List<MetronomeCreditTypeConversion> credit_type_conversions { get; set; }
    
    public MetronomeRateCard() {
        this.aliases = new List<MetronomeAlias>();
        this.credit_type_conversions = new List<MetronomeCreditTypeConversion>();
        this.custom_fields = new Map<String, Object>();
    }
}
