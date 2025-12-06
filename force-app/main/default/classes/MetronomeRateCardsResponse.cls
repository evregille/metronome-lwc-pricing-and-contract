// Wrapper class for the rate cards API response
public class MetronomeRateCardsResponse {
    @AuraEnabled public List<MetronomeRateCard> data { get; set; }
    @AuraEnabled public String next_page { get; set; }
    
    public MetronomeRateCardsResponse() {
        this.data = new List<MetronomeRateCard>();
    }
}
