import Foundation
import XCTest
@testable import KeyVoxPromotions

final class PromotionSelectionTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_000_000)
    private let audience = PromotionAudience(platform: .iOS, appVersion: "1.4.0")

    func testSelectsFirstEligibleCampaignAndKeepsItWithinInterval() {
        let manifest = makeManifest()

        let initial = PromotionSelector.select(
            manifest: manifest,
            audience: audience,
            now: now,
            previousState: nil,
            previewCampaignID: nil
        )
        let retained = PromotionSelector.select(
            manifest: manifest,
            audience: audience,
            now: now.addingTimeInterval(71 * 60 * 60),
            previousState: initial.state,
            previewCampaignID: nil
        )

        XCTAssertEqual(initial.campaign?.id, "first")
        XCTAssertEqual(retained.campaign?.id, "first")
        XCTAssertEqual(retained.state, initial.state)
    }

    func testAdvancesInManifestOrderAfterInterval() {
        let manifest = makeManifest()
        let previousState = PromotionSelectionState(campaignID: "first", selectedAt: now)

        let selection = PromotionSelector.select(
            manifest: manifest,
            audience: audience,
            now: now.addingTimeInterval(72 * 60 * 60),
            previousState: previousState,
            previewCampaignID: nil
        )

        XCTAssertEqual(selection.campaign?.id, "second")
        XCTAssertEqual(selection.state?.selectedAt, now.addingTimeInterval(72 * 60 * 60))
    }

    func testPreviewIDBypassesDateAndMinimumVersionButNotPlatform() {
        let unavailable = PromotionCampaign(
            id: "future-ios",
            targets: [PromotionTarget(platform: .iOS, minimumAppVersion: "99.0.0")],
            icon: PromotionIcon(kind: .systemImage, name: "star"),
            title: "Future",
            message: "Future",
            startsAt: now.addingTimeInterval(10_000)
        )
        let wrongPlatform = PromotionCampaign(
            id: "mac-only",
            targets: [PromotionTarget(platform: .macOS)],
            icon: PromotionIcon(kind: .systemImage, name: "star"),
            title: "Mac",
            message: "Mac"
        )
        let manifest = PromotionManifest(
            selection: PromotionSelectionPolicy(mode: .static),
            campaigns: [unavailable, wrongPlatform]
        )

        let preview = PromotionSelector.select(
            manifest: manifest,
            audience: audience,
            now: now,
            previousState: nil,
            previewCampaignID: "future-ios"
        )
        let wrongPlatformPreview = PromotionSelector.select(
            manifest: manifest,
            audience: audience,
            now: now,
            previousState: nil,
            previewCampaignID: "mac-only"
        )

        XCTAssertEqual(preview.campaign?.id, "future-ios")
        XCTAssertNil(wrongPlatformPreview.campaign)
    }

    func testFiltersDatesVersionsAndPlatforms() {
        let manifest = PromotionManifest(
            selection: PromotionSelectionPolicy(mode: .static),
            campaigns: [
                makeCampaign(id: "mac", platform: .macOS),
                makeCampaign(id: "newer", minimumAppVersion: "1.4.1"),
                makeCampaign(id: "eligible", minimumAppVersion: "1.4"),
            ]
        )

        let selection = PromotionSelector.select(
            manifest: manifest,
            audience: audience,
            now: now,
            previousState: nil,
            previewCampaignID: nil
        )

        XCTAssertEqual(selection.campaign?.id, "eligible")
    }

    func testSelectsAndroidCampaignForAndroidAudience() {
        let manifest = PromotionManifest(
            selection: PromotionSelectionPolicy(mode: .static),
            campaigns: [
                makeCampaign(id: "ios", platform: .iOS),
                makeCampaign(id: "android", platform: .android),
            ]
        )

        let selection = PromotionSelector.select(
            manifest: manifest,
            audience: PromotionAudience(platform: .android, appVersion: "0.1"),
            now: now,
            previousState: nil,
            previewCampaignID: nil
        )

        XCTAssertEqual(selection.campaign?.id, "android")
    }

    func testBrowsableCampaignsAreTheEligibleOnesInManifestOrder() {
        let manifest = PromotionManifest(
            selection: PromotionSelectionPolicy(mode: .rotating, intervalHours: 72),
            campaigns: [
                makeCampaign(id: "first"),
                makeCampaign(id: "mac", platform: .macOS),
                makeCampaign(id: "newer", minimumAppVersion: "1.4.1"),
                makeCampaign(id: "second"),
            ]
        )

        let campaigns = PromotionSelector.campaigns(
            manifest: manifest,
            audience: audience,
            now: now,
            previewCampaignID: nil
        )

        XCTAssertEqual(campaigns.map(\.id), ["first", "second"])
    }

    func testBrowsableCampaignsWhilePreviewingAreOnlyThePreviewedOne() {
        let manifest = PromotionManifest(
            selection: PromotionSelectionPolicy(mode: .rotating, intervalHours: 72),
            campaigns: [
                makeCampaign(id: "first"),
                makeCampaign(id: "future", minimumAppVersion: "99.0.0"),
            ]
        )

        let campaigns = PromotionSelector.campaigns(
            manifest: manifest,
            audience: audience,
            now: now,
            previewCampaignID: "future"
        )

        XCTAssertEqual(campaigns.map(\.id), ["future"])
    }

    func testMovesOnFromAScheduledCampaignThatStoppedApplying() {
        let manifest = PromotionManifest(
            selection: PromotionSelectionPolicy(mode: .rotating, intervalHours: 72),
            campaigns: [
                makeCampaign(id: "first"),
                makeCampaign(id: "conditional", showWhile: ["setting-off"]),
                makeCampaign(id: "third"),
            ]
        )
        let previousState = PromotionSelectionState(campaignID: "conditional", selectedAt: now)

        let selection = PromotionSelector.select(
            manifest: manifest,
            audience: audience,
            now: now.addingTimeInterval(60),
            previousState: previousState,
            previewCampaignID: nil
        )

        XCTAssertEqual(selection.campaign?.id, "third")
        XCTAssertEqual(selection.state?.campaignID, "third")
    }

    func testScreenActionsNeedAScreenTheAppCanOpen() {
        let manifest = PromotionManifest(
            selection: PromotionSelectionPolicy(mode: .static),
            campaigns: [
                makeCampaign(id: "known", action: .screen("settings")),
                makeCampaign(id: "unknown", action: .screen("future-screen")),
                makeCampaign(id: "web", action: .web(URL(string: "https://example.com")!)),
            ]
        )

        let campaigns = PromotionSelector.campaigns(
            manifest: manifest,
            audience: PromotionAudience(platform: .iOS, appVersion: "1.4.0", screens: ["settings"]),
            now: now,
            previewCampaignID: nil
        )

        XCTAssertEqual(campaigns.map(\.id), ["known", "web"])
    }

    func testCampaignsShowOnlyWhileEveryConditionHolds() {
        let manifest = PromotionManifest(
            selection: PromotionSelectionPolicy(mode: .static),
            campaigns: [
                makeCampaign(id: "always"),
                makeCampaign(id: "while-off", showWhile: ["setting-off"]),
                makeCampaign(id: "while-both", showWhile: ["setting-off", "other-fact"]),
            ]
        )

        let campaigns = PromotionSelector.campaigns(
            manifest: manifest,
            audience: PromotionAudience(platform: .iOS, appVersion: "1.4.0", facts: ["setting-off"]),
            now: now,
            previewCampaignID: nil
        )

        XCTAssertEqual(campaigns.map(\.id), ["always", "while-off"])
    }

    private func makeManifest() -> PromotionManifest {
        PromotionManifest(
            selection: PromotionSelectionPolicy(mode: .rotating, intervalHours: 72),
            campaigns: [makeCampaign(id: "first"), makeCampaign(id: "second")]
        )
    }

    private func makeCampaign(
        id: String,
        platform: PromotionPlatform = .iOS,
        minimumAppVersion: String? = nil,
        action: PromotionAction? = nil,
        showWhile: [String] = []
    ) -> PromotionCampaign {
        PromotionCampaign(
            id: id,
            targets: [PromotionTarget(platform: platform, minimumAppVersion: minimumAppVersion)],
            icon: PromotionIcon(kind: .systemImage, name: "star"),
            title: id,
            message: id,
            buttonTitle: action == nil ? nil : "Open",
            action: action,
            showWhile: showWhile
        )
    }
}
