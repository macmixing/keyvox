import Foundation

public enum PromotionDefaults {
    public static let manifestURL = URL(
        string: "https://raw.githubusercontent.com/macmixing/keyvox/main/Packages/KeyVoxPromotions/Sources/KeyVoxPromotions/Resources/campaigns.json"
    )!
    /// Named for manifest schema 2, so no install carries state saved for schema 1 campaigns.
    public static let productionStateNamespace = "KeyVoxPromotions.Production.Schema2"
    public static let previewStateNamespace = "KeyVoxPromotions.Preview"
}
