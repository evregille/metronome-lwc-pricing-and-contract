// Wrapper class for credit type conversion
public class MetronomeCreditTypeConversion {
    @AuraEnabled public String fiat_per_custom_credit { get; set; }
    @AuraEnabled public MetronomeCreditType custom_credit_type { get; set; }
}
