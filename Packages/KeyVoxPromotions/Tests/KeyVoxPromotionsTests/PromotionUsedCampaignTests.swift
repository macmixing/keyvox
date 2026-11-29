import Foundation
import XCTest
@testable import KeyVoxPromotions

final class PromotionUsedCampaignTests: XCTestCase {
    func testReadsResetValues() {
        XCTAssertEqual(PromotionUsedCampaignOptions(showsUsedCampaigns: false, resetValue: nil).forgetting, .none)
        XCTAssertEqual(PromotionUsedCampaignOptions(showsUsedCampaigns: false, resetValue: " ").forgetting, .none)
        XCTAssertEqual(PromotionUsedCampaignOptions(showsUsedCampaigns: false, resetValue: "ALL").forgetting, .all)
        XCTAssertEqual(
            PromotionUsedCampaignOptions(showsUsedCampaigns: false, resetValue: "first, second,").forgetting,
            .campaigns(["first", "second"])
        )
    }

    func testDecodesHideAfterAction() throws {
        let data = Data("""
        {
          "schemaVersion": 2,
          "selection": { "mode": "static" },
          "campaigns": [
            { "id": "hides", "targets": [{ "platform": "ios" }], "title": "T", "message": "M",
              "buttonTitle": "Open", "action": { "kind": "web", "url": "https://example.com" }, "hideAfterAction": true },
            { "id": "stays", "targets": [{ "platform": "ios" }], "title": "T", "message": "M" }
          ]
        }
        """.utf8)

        let manifest = try PromotionManifestDecoder.decode(data)

        XCTAssertEqual(manifest.campaigns.map(\.hideAfterAction), [true, false])
    }

    func testDecodesDismissibleLeniently() throws {
        let data = Data("""
        {
          "schemaVersion": 2,
          "selection": { "mode": "static" },
          "campaigns": [
            { "id": "closes", "targets": [{ "platform": "ios" }], "title": "T", "message": "M", "dismissible": true },
            { "id": "unreadable", "targets": [{ "platform": "ios" }], "title": "T", "message": "M", "dismissible": "yes" },
            { "id": "missing", "targets": [{ "platform": "ios" }], "title": "T", "message": "M" }
          ]
        }
        """.utf8)

        let manifest = try PromotionManifestDecoder.decode(data)

        XCTAssertEqual(manifest.campaigns.map(\.id), ["closes", "unreadable", "missing"])
        XCTAssertEqual(manifest.campaigns.map(\.dismissible), [true, false, false])
    }

    @MainActor
    func testClosingHidesOnlyCampaignsThatOfferIt() throws {
        let (_, stateStore) = try makeCenter()
        let campaigns = [
            makeCampaign(id: "hides", hideAfterAction: true),
            makeCampaign(id: "closes", hideAfterAction: false, dismissible: true),
            makeCampaign(id: "stays", hideAfterAction: false),
        ]
        let center = makeCenter(stateStore: stateStore, options: PromotionUsedCampaignOptions(), campaigns: campaigns)

        center.dismissCampaign(withID: "hides")
        center.dismissCampaign(withID: "closes")
        let relaunched = makeCenter(stateStore: stateStore, options: PromotionUsedCampaignOptions(), campaigns: campaigns)

        XCTAssertEqual(center.campaigns.map(\.id), ["hides", "stays"])
        XCTAssertEqual(relaunched.campaigns.map(\.id), ["hides", "stays"])
    }

    @MainActor
    func testUsingAButtonHidesOnlyCampaignsThatHideAfterIt() throws {
        let (center, _) = try makeCenter()

        center.recordAction(forCampaignID: "stays")
        center.recordAction(forCampaignID: "hides")

        XCTAssertEqual(center.campaigns.map(\.id), ["stays"])
        XCTAssertEqual(center.currentCampaign?.id, "stays")
    }

    @MainActor
    func testShowingUsedCampaignsKeepsThemUsed() throws {
        let (center, stateStore) = try makeCenter()
        center.recordAction(forCampaignID: "hides")

        let showing = makeCenter(stateStore: stateStore, options: PromotionUsedCampaignOptions(showsUsedCampaigns: true))
        let hiding = makeCenter(stateStore: stateStore, options: PromotionUsedCampaignOptions())

        XCTAssertEqual(showing.campaigns.map(\.id), ["hides", "stays"])
        XCTAssertEqual(hiding.campaigns.map(\.id), ["stays"])
    }

    @MainActor
    func testForgettingUsedCampaignsShowsThemAgain() throws {
        let (center, stateStore) = try makeCenter()
        center.recordAction(forCampaignID: "hides")

        let forgotten = makeCenter(
            stateStore: stateStore,
            options: PromotionUsedCampaignOptions(showsUsedCampaigns: false, resetValue: "hides")
        )
        let afterForgetting = makeCenter(stateStore: stateStore, options: PromotionUsedCampaignOptions())

        XCTAssertEqual(forgotten.campaigns.map(\.id), ["hides", "stays"])
        XCTAssertEqual(afterForgetting.campaigns.map(\.id), ["hides", "stays"])

        afterForgetting.recordAction(forCampaignID: "hides")
        let allForgotten = makeCenter(
            stateStore: stateStore,
            options: PromotionUsedCampaignOptions(showsUsedCampaigns: false, resetValue: "all")
        )

        XCTAssertEqual(allForgotten.campaigns.map(\.id), ["hides", "stays"])
    }

    @MainActor
    private func makeCenter() throws -> (PromotionCenter, PromotionStateStore) {
        let suiteName = "KeyVoxPromotionsUsedCampaignTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        addTeardownBlock { defaults.removePersistentDomain(forName: suiteName) }
        let stateStore = PromotionStateStore(defaults: defaults, namespace: "Test")
        return (makeCenter(stateStore: stateStore, options: PromotionUsedCampaignOptions()), stateStore)
    }

    @MainActor
    private func makeCenter(
        stateStore: PromotionStateStore,
        options: PromotionUsedCampaignOptions,
        campaigns: [PromotionCampaign]? = nil
    ) -> PromotionCenter {
        PromotionCenter(
            repository: PromotionManifestRepository(source: .bundled, stateStore: stateStore),
            stateStore: stateStore,
            audience: PromotionAudience(platform: .iOS, appVersion: "1.0.0"),
            initialManifest: PromotionManifest(
                selection: PromotionSelectionPolicy(mode: .static),
                campaigns: campaigns ?? [
                    makeCampaign(id: "hides", hideAfterAction: true),
                    makeCampaign(id: "stays", hideAfterAction: false),
                ]
            ),
            usedCampaignOptions: options
        )
    }

    private func makeCampaign(id: String, hideAfterAction: Bool, dismissible: Bool = false) -> PromotionCampaign {
        PromotionCampaign(
            id: id,
            targets: [PromotionTarget(platform: .iOS)],
            icon: PromotionIcon(kind: .systemImage, name: "star"),
            title: id,
            message: id,
            buttonTitle: "Open",
            action: .web(URL(string: "https://example.com")!),
            hideAfterAction: hideAfterAction,
            dismissible: dismissible
        )
    }
}
