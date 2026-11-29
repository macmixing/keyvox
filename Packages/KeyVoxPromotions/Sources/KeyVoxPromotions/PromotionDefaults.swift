import Foundation

public enum PromotionDefaults {
    public static let manifestURL = URL(
        string: "https://raw.githubusercontent.com/macmixing/keyvox/main/Packages/KeyVoxPromotions/Sources/KeyVoxPromotions/Resources/campaigns.json"
    )!
    /// Named for manifest schema 2, so every install starts its rotation over at the first
    /// campaign instead of continuing from a schema 1 rotation.
    public static let productionStateNamespace = "KeyVoxPromotions.Production.Schema2"
    public static let previewStateNamespace = "KeyVoxPromotions.Preview"
}
