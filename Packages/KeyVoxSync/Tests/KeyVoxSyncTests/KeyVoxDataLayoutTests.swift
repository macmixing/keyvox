import CoreData
import XCTest
@testable import KeyVoxSync

final class KeyVoxDataLayoutTests: XCTestCase {
    func testLayoutHasScratchAndClipWithRecordClasses() throws {
        let model = try XCTUnwrap(KeyVoxDataLayout.model)
        let entities = model.entitiesByName
        XCTAssertEqual(Set(entities.keys), ["Scratch", "Clip"])
        XCTAssertEqual(entities["Scratch"]?.managedObjectClassName, "ScratchRecord")
        XCTAssertEqual(entities["Clip"]?.managedObjectClassName, "ClipRecord")
        XCTAssertEqual(
            Set(entities["Clip"]?.attributesByName.keys.map { $0 } ?? []),
            ["color", "createdAt", "id", "layoutVersion", "modifiedAt", "shape", "starredPosition", "text", "unstarredAt"]
        )
        XCTAssertEqual(Set(entities["Scratch"]?.attributesByName.keys.map { $0 } ?? []), ["layoutVersion", "modifiedAt", "starredPosition", "text"])
    }

    func testLayoutMeetsICloudRules() throws {
        let model = try XCTUnwrap(KeyVoxDataLayout.model)
        for entity in model.entities {
            XCTAssertTrue(entity.uniquenessConstraints.isEmpty)
            XCTAssertTrue(entity.attributesByName.values.allSatisfy { $0.isOptional || $0.defaultValue != nil })
        }
    }

    func testOnlyClipAndScratchTextAreEncrypted() throws {
        let model = try XCTUnwrap(KeyVoxDataLayout.model)
        let encrypted = model.entities.flatMap { entity in
            entity.attributesByName.values
                .filter(\.allowsCloudEncryption)
                .map { "\(entity.name ?? "").\($0.name)" }
        }
        XCTAssertEqual(Set(encrypted), ["Clip.text", "Scratch.text"])
    }
}
