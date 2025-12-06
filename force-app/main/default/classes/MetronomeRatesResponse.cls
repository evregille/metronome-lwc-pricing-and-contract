// Wrapper class for the API response
public class MetronomeRatesResponse {
    @AuraEnabled public List<MetronomeRate> rates { get; set; }
    @AuraEnabled public String next_page { get; set; }
    @AuraEnabled public List<MetronomeRate> data { get; set; }
    
    public MetronomeRatesResponse() {
        this.rates = new List<MetronomeRate>();
        this.data = new List<MetronomeRate>();
    }
}
