import Foundation
import KeyVoxPromotions

/// Owns shared campaign selection for the Android process; Java only renders its output.
@MainActor
final class AndroidPromotionCoordinator {
    static var shared: AndroidPromotionCoordinator?
    /// The language of the translation Android loaded for the app; the campaign wording follows it.
    private static var languageCode: String?
    /// Where the campaign state is kept: Foundation does not save user defaults to disk on Android.
    private static var stateDirectory: URL?

    private let center: PromotionCenter

    static func setLanguage(_ code: String) {
        guard languageCode != code else { return }
        languageCode = code
        shared?.publishCurrentCampaign()
    }

    static func install(resources: URL, stateDirectory: URL, appVersion: String) throws {
        try PromotionResources.configure(
            bundleURL: resources.appendingPathComponent("KeyVoxPromotions_KeyVoxPromotions.resources")
        )
        self.stateDirectory = stateDirectory
        guard shared == nil else { return }
        shared = AndroidPromotionCoordinator(
            appVersion: appVersion,
            usesBundledManifest: false,
            previewCampaignID: nil
        )
    }

    /// Replaces the campaigns with a debug configuration: the bundled manifest, one previewed
    /// campaign, or showing or forgetting campaigns whose button was used.
    static func configurePreview(
        appVersion: String,
        usesBundledManifest: Bool,
        previewCampaignID: String?,
        usedCampaignOptions: PromotionUsedCampaignOptions
    ) {
        shared = AndroidPromotionCoordinator(
            appVersion: appVersion,
            usesBundledManifest: usesBundledManifest,
            previewCampaignID: previewCampaignID,
            usedCampaignOptions: usedCampaignOptions
        )
    }

    private init(
        appVersion: String,
        usesBundledManifest: Bool,
        previewCampaignID: String?,
        usedCampaignOptions: PromotionUsedCampaignOptions = PromotionUsedCampaignOptions()
    ) {
        center = PromotionCenter(
            platform: .android,
            appVersion: appVersion,
            defaults: .standard,
            usesBundledManifest: usesBundledManifest,
            previewCampaignID: previewCampaignID,
            usedCampaignOptions: usedCampaignOptions,
            stateDirectory: Self.stateDirectory
        )
        publishCurrentCampaign()
    }

    /// The app went to the background, so its next return passes the lasting campaigns' turn.
    func appDidEnterBackground() {
        center.appDidEnterBackground()
    }

    /// The app came to the front: the next lasting campaign may take its turn leading, and the
    /// manifest is fetched again. Sends the campaigns only when the lead changed.
    func appDidBecomeActive() {
        let leadingID = center.currentCampaign?.id
        center.appDidBecomeActive()
        if center.currentCampaign?.id != leadingID {
            publishCurrentCampaign()
        }
    }

    /// Records that a campaign's button was used and sends the campaigns that still show.
    func recordAction(forCampaignID campaignID: String) {
        center.recordAction(forCampaignID: campaignID)
        publishCurrentCampaign()
    }

    /// Hides a campaign whose card's close button was used and sends the campaigns that still show.
    func dismissCampaign(withID campaignID: String) {
        center.dismissCampaign(withID: campaignID)
        publishCurrentCampaign()
    }

    /// Sends the leading campaign and every campaign the user can browse, in the app's language.
    private func publishCurrentCampaign() {
        let campaign = center.currentCampaign
        EngineEvent(
            kind: .promotionConfigured,
            campaign: campaign,
            campaignCopy: campaign.map { AndroidPromotionCopy($0.copy(forLanguage: Self.languageCode)) },
            campaigns: center.campaigns.map {
                AndroidPromotionPage(campaign: $0, copy: AndroidPromotionCopy($0.copy(forLanguage: Self.languageCode)))
            }
        ).send()
    }
}
