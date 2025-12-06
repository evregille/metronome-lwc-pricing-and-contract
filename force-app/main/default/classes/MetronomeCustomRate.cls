// Wrapper class for custom rate
public class MetronomeCustomRate {
    @AuraEnabled public String type { get; set; }
    @AuraEnabled public String minimum { get; set; }
    @AuraEnabled public List<MetronomeTier> tiers { get; set; }
    
    public MetronomeCustomRate() {
        this.tiers = new List<MetronomeTier>();
    }
}
