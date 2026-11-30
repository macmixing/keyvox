import KeyVoxPromotions

/// One campaign Java can show in the Home carousel, with the wording chosen for the app's language.
struct AndroidPromotionPage: Encodable {
    let campaign: PromotionCampaign
    let copy: AndroidPromotionCopy
}
