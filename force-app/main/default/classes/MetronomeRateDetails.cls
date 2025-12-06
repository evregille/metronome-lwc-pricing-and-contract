// Wrapper class for rate details
public class MetronomeRateDetails {
    @AuraEnabled public String rate_type { get; set; }
    @AuraEnabled public Decimal price { get; set; }
    @AuraEnabled public Boolean use_list_prices { get; set; }
    @AuraEnabled public MetronomeCreditType credit_type { get; set; }
    @AuraEnabled public MetronomeCustomRate custom_rate { get; set; }
}
