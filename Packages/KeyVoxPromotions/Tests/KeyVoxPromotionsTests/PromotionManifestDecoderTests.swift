import Foundation
import XCTest
@testable import KeyVoxPromotions

final class PromotionManifestDecoderTests: XCTestCase {
    func testBundledManifestIsValidAndContainsEachPlatformCampaign() throws {
        let data = try PromotionManifestRepository.bundledManifestData()
        let manifest = try PromotionManifestDecoder.decode(data)
        let rawCampaigns = try XCTUnwrap(
            (try JSONSerialization.jsonObject(with: data) as? [String: Any])?["campaigns"] as? [Any]
        )

        XCTAssertEqual(manifest.schemaVersion, PromotionManifest.supportedSchemaVersion)
        XCTAssertEqual(manifest.selection, PromotionSelectionPolicy(mode: .rotating, intervalHours: 72))
        XCTAssertEqual(manifest.campaigns.count, rawCampaigns.count, "Every bundled campaign must be valid")
        XCTAssertTrue(manifest.campaigns.contains { campaign in
            campaign.id == "ios-compact-keys"
                && campaign.targets.contains { $0.platform == .iOS }
        })
        XCTAssertTrue(manifest.campaigns.contains { campaign in
            campaign.id == "macos-keyvox-for-iphone"
                && campaign.targets.contains { $0.platform == .macOS }
        })
    }

    func testKeepsTheFirstCampaignForARepeatedID() throws {
        let manifest = try PromotionManifestDecoder.decode(manifestData(campaigns: [
            campaignJSON(id: "repeated", title: "First"),
            campaignJSON(id: "repeated", title: "Second"),
        ]))

        XCTAssertEqual(manifest.campaigns.map(\.title), ["First"])
    }

    func testDropsOnlyCampaignsItCannotRead() throws {
        let manifest = try PromotionManifestDecoder.decode(manifestData(campaigns: [
            campaignJSON(id: "readable"),
            campaignJSON(id: "future-action", extra: #""buttonTitle": "Go", "action": { "kind": "future", "value": 1 }"#),
            #""not a campaign""#,
            campaignJSON(id: "invalid-url", extra: #""buttonTitle": "Go", "action": { "kind": "web", "url": "http://example.com" }"#),
            campaignJSON(id: "also-readable", extra: #""futureField": { "anything": [1, 2] }"#),
        ]))

        XCTAssertEqual(manifest.campaigns.map(\.id), ["readable", "also-readable"])
    }

    func testKeepsACampaignWhoseOptionalPartsItCannotRead() throws {
        let optionalParts = """
        "sharing": { "url": 42 },
        "localizations": {
          "de": { "title": "Titel", "message": "Nachricht", "sharingTitle": "Teilen" },
          "fr": { "title": 3 },
          "es": { "title": " ", "message": "Mensaje" }
        }
        """
        let manifest = try PromotionManifestDecoder.decode(manifestData(campaigns: [
            campaignJSON(id: "lenient", icon: #"{ "kind": "future" }"#, extra: optionalParts),
        ]))

        let campaign = try XCTUnwrap(manifest.campaigns.first)
        XCTAssertEqual(campaign.icon, PromotionIcon(kind: .appBundleIcon))
        XCTAssertNil(campaign.sharing)
        XCTAssertEqual(campaign.localizations.map { Set($0.keys) }, ["de"])
        XCTAssertNil(campaign.localizations?["de"]?.sharingTitle)
    }

    func testDropsACampaignWhoseConditionsItCannotRead() throws {
        let manifest = try PromotionManifestDecoder.decode(manifestData(campaigns: [
            campaignJSON(id: "text-condition", extra: #""showWhile": "setting-off""#),
            campaignJSON(id: "number-condition", extra: #""showWhile": ["setting-off", 7]"#),
            campaignJSON(id: "readable", extra: #""showWhile": ["setting-off"]"#),
        ]))

        XCTAssertEqual(manifest.campaigns.map(\.id), ["readable"])
    }

    func testRotationItCannotUseShowsCampaignsWithoutRotating() throws {
        let unknownMode = Data(#"{ "schemaVersion": 2, "selection": { "mode": "future" }, "campaigns": [] }"#.utf8)
        let badInterval = Data(
            #"{ "schemaVersion": 2, "selection": { "mode": "rotating", "intervalHours": 0 }, "campaigns": [] }"#.utf8
        )

        let missingSelection = Data(#"{ "schemaVersion": 2, "campaigns": [] }"#.utf8)

        XCTAssertEqual(try PromotionManifestDecoder.decode(unknownMode).selection.mode, .static)
        XCTAssertEqual(try PromotionManifestDecoder.decode(missingSelection).selection.mode, .static)
        XCTAssertNil(try PromotionManifestDecoder.decode(badInterval).selection.interval)
    }

    func testSkipsTargetsForPlatformsItDoesNotKnow() throws {
        let manifest = try PromotionManifestDecoder.decode(manifestData(campaigns: [
            campaignJSON(id: "mixed", targets: #"[{ "platform": "future" }, { "platform": "ios" }]"#),
            campaignJSON(id: "future-only", targets: #"[{ "platform": "future" }]"#),
        ]))

        XCTAssertEqual(manifest.campaigns.map(\.id), ["mixed"])
        XCTAssertEqual(manifest.campaigns.first?.targets, [PromotionTarget(platform: .iOS)])
    }

    func testDecodesWebAndScreenActionsAndConditions() throws {
        let manifest = try PromotionManifestDecoder.decode(manifestData(campaigns: [
            campaignJSON(id: "web", extra: #""buttonTitle": "Open", "action": { "kind": "web", "url": "https://example.com" }"#),
            campaignJSON(
                id: "screen",
                extra: #""buttonTitle": "Open", "action": { "kind": "screen", "screen": "settings" }, "showWhile": ["setting-off"]"#
            ),
        ]))

        XCTAssertEqual(manifest.campaigns[0].action, .web(URL(string: "https://example.com")!))
        XCTAssertEqual(manifest.campaigns[1].action, .screen("settings"))
        XCTAssertEqual(manifest.campaigns[1].showWhile, ["setting-off"])
    }

    func testRejectsAnotherSchemaVersion() {
        let data = Data(#"{ "schemaVersion": 1, "selection": { "mode": "static" }, "campaigns": [] }"#.utf8)

        XCTAssertThrowsError(try PromotionManifestDecoder.decode(data)) { error in
            XCTAssertEqual(error as? PromotionManifestError, .unsupportedSchemaVersion(1))
        }
    }

    func testValidatorRejectsNonHTTPSWebAction() {
        let campaign = PromotionCampaign(
            id: "bad-url",
            targets: [PromotionTarget(platform: .iOS)],
            icon: PromotionIcon(kind: .systemImage, name: "star"),
            title: "Title",
            message: "Message",
            buttonTitle: "Open",
            action: .web(URL(string: "http://example.com")!)
        )

        XCTAssertThrowsError(try PromotionCampaignValidator.validate(campaign)) { error in
            XCTAssertEqual(error as? PromotionManifestError, .invalidURL("bad-url"))
        }
    }

    func testEncodedManifestDecodesToTheSameCampaigns() throws {
        let manifest = try PromotionManifestDecoder.decode(manifestData(campaigns: [
            campaignJSON(
                id: "screen",
                extra: #""buttonTitle": "Open", "action": { "kind": "screen", "screen": "settings" }, "showWhile": ["setting-off"]"#
            ),
        ]))

        let decoded = try PromotionManifestDecoder.decode(JSONEncoder().encode(manifest))

        XCTAssertEqual(decoded, manifest)
    }

    private func manifestData(campaigns: [String]) -> Data {
        Data("""
        {
          "schemaVersion": 2,
          "selection": { "mode": "static" },
          "campaigns": [\(campaigns.joined(separator: ",\n"))]
        }
        """.utf8)
    }

    private func campaignJSON(
        id: String,
        title: String = "Title",
        targets: String = #"[{ "platform": "ios" }]"#,
        icon: String = #"{ "kind": "systemImage", "name": "star" }"#,
        extra: String? = nil
    ) -> String {
        """
        {
          "id": "\(id)",
          "targets": \(targets),
          "icon": \(icon),
          "title": "\(title)",
          "message": "Message"\(extra.map { ",\n  \($0)" } ?? "")
        }
        """
    }
}
