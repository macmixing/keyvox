import Foundation
import XCTest
@testable import KeyVoxPromotions

final class PromotionStateStoreTests: XCTestCase {
    func testProductionAndPreviewNamespacesRemainIndependent() throws {
        let suiteName = "KeyVoxPromotionsTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let productionStore = PromotionStateStore(defaults: defaults, namespace: "Production")
        let previewStore = PromotionStateStore(defaults: defaults, namespace: "Preview")
        let productionState = PromotionSelectionState(campaignID: "production")
        let previewState = PromotionSelectionState(campaignID: "preview")

        productionStore.setSelectionState(productionState)
        previewStore.setSelectionState(previewState)

        XCTAssertEqual(productionStore.selectionState(), productionState)
        XCTAssertEqual(previewStore.selectionState(), previewState)
    }

    func testFileStoreKeepsStateForTheNextStore() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("KeyVoxPromotionsTests.\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let fileURL = directory.appendingPathComponent("Production.json")
        let state = PromotionSelectionState(campaignID: "scheduled")

        let store = PromotionStateStore(fileURL: fileURL)
        store.setCachedManifestData(Data("manifest".utf8))
        store.setSelectionState(state)
        store.setUsedCampaignIDs(["used"])
        let nextStore = PromotionStateStore(fileURL: fileURL)

        XCTAssertEqual(nextStore.cachedManifestData(), Data("manifest".utf8))
        XCTAssertEqual(nextStore.selectionState(), state)
        XCTAssertEqual(nextStore.usedCampaignIDs(), ["used"])

        nextStore.setUsedCampaignIDs([])
        nextStore.setSelectionState(nil)

        XCTAssertEqual(PromotionStateStore(fileURL: fileURL).usedCampaignIDs(), [])
        XCTAssertNil(PromotionStateStore(fileURL: fileURL).selectionState())
    }
}
