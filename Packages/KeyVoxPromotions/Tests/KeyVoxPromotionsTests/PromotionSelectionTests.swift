import Foundation
import XCTest
@testable import KeyVoxPromotions

final class PromotionSelectionTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_000_000)
    private let audience = PromotionAudience(platform: .iOS, appVersion: "1.4.0")

    func testTheFirstCampaignThatCanGoAwayLeads() {
        let manifest = PromotionManifest(campaigns: [
            makeCampaign(id: "lasting"),
            makeCampaign(id: "closes", dismissible: true),
            makeCampaign(id: "hides", hideAfterAction: true),
        ])

        let leading = PromotionSelector.select(
            manifest: manifest,
            audience: audience,
            now: now,
            turnCampaignID: "lasting",
            previewCampaignID: nil
        )
        let afterClosing = PromotionSelector.select(
            manifest: manifest,
            audience: audience,
            now: now,
            turnCampaignID: "lasting",
            previewCampaignID: nil,
            hiddenCampaignIDs: ["closes"]
        )

        XCTAssertEqual(leading?.id, "closes")
        XCTAssertEqual(afterClosing?.id, "hides")
    }

    func testOnceOnlyLastingCampaignsAreLeftTheOneWhoseTurnItIsLeads() {
        let manifest = PromotionManifest(campaigns: [
            makeCampaign(id: "closes", dismissible: true),
            makeCampaign(id: "first"),
            makeCampaign(id: "second"),
        ])

        func leading(turn: String?) -> String? {
            PromotionSelector.select(
                manifest: manifest,
                audience: audience,
                now: now,
                turnCampaignID: turn,
                previewCampaignID: nil,
                hiddenCampaignIDs: ["closes"]
            )?.id
        }

        XCTAssertEqual(leading(turn: nil), "first")
        XCTAssertEqual(leading(turn: "second"), "second")
    }

    func testTheTurnPassesInManifestOrderAndWrapsAround() {
        let manifest = PromotionManifest(campaigns: [makeCampaign(id: "first"), makeCampaign(id: "second")])

        let afterFirst = PromotionSelector.nextTurn(after: "first", manifest: manifest, audience: audience, now: now)
        let afterSecond = PromotionSelector.nextTurn(after: "second", manifest: manifest, audience: audience, now: now)

        XCTAssertEqual(afterFirst?.id, "second")
        XCTAssertEqual(afterSecond?.id, "first")
    }

    func testTheTurnStaysWhileACampaignThatCanGoAwayLeads() {
        let manifest = PromotionManifest(campaigns: [
            makeCampaign(id: "lasting"),
            makeCampaign(id: "closes", dismissible: true),
        ])

        XCTAssertNil(PromotionSelector.nextTurn(after: "closes", manifest: manifest, audience: audience, now: now))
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
            campaigns: [unavailable, wrongPlatform]
        )

        let preview = PromotionSelector.select(
            manifest: manifest,
            audience: audience,
            now: now,
            turnCampaignID: nil,
            previewCampaignID: "future-ios"
        )
        let wrongPlatformPreview = PromotionSelector.select(
            manifest: manifest,
            audience: audience,
            now: now,
            turnCampaignID: nil,
            previewCampaignID: "mac-only"
        )

        XCTAssertEqual(preview?.id, "future-ios")
        XCTAssertNil(wrongPlatformPreview)
    }

    func testFiltersDatesVersionsAndPlatforms() {
        let manifest = PromotionManifest(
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
            turnCampaignID: nil,
            previewCampaignID: nil
        )

        XCTAssertEqual(selection?.id, "eligible")
    }

    func testSelectsAndroidCampaignForAndroidAudience() {
        let manifest = PromotionManifest(
            campaigns: [
                makeCampaign(id: "ios", platform: .iOS),
                makeCampaign(id: "android", platform: .android),
            ]
        )

        let selection = PromotionSelector.select(
            manifest: manifest,
            audience: PromotionAudience(platform: .android, appVersion: "0.1"),
            now: now,
            turnCampaignID: nil,
            previewCampaignID: nil
        )

        XCTAssertEqual(selection?.id, "android")
    }

    func testBrowsableCampaignsAreTheEligibleOnesInManifestOrder() {
        let manifest = PromotionManifest(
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

    func testMovesOnFromALastingCampaignThatStoppedApplying() {
        let manifest = PromotionManifest(campaigns: [
            makeCampaign(id: "first"),
            makeCampaign(id: "conditional", showWhile: ["setting-off"]),
            makeCampaign(id: "third"),
        ])

        let leading = PromotionSelector.select(
            manifest: manifest,
            audience: audience,
            now: now,
            turnCampaignID: "conditional",
            previewCampaignID: nil
        )

        XCTAssertEqual(leading?.id, "third")
    }

    func testScreenActionsNeedAScreenTheAppCanOpen() {
        let manifest = PromotionManifest(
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

    private func makeCampaign(
        id: String,
        platform: PromotionPlatform = .iOS,
        minimumAppVersion: String? = nil,
        action: PromotionAction? = nil,
        showWhile: [String] = [],
        dismissible: Bool = false,
        hideAfterAction: Bool = false
    ) -> PromotionCampaign {
        PromotionCampaign(
            id: id,
            targets: [PromotionTarget(platform: platform, minimumAppVersion: minimumAppVersion)],
            icon: PromotionIcon(kind: .systemImage, name: "star"),
            title: id,
            message: id,
            buttonTitle: action == nil ? nil : "Open",
            action: action,
            showWhile: showWhile,
            hideAfterAction: hideAfterAction,
            dismissible: dismissible
        )
    }
}
