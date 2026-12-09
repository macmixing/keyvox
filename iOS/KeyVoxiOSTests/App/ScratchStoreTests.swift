import CoreData
import Foundation
import Testing
@testable import KeyVox_iOS

@MainActor
struct ScratchStoreTests {
    @Test func editsAndClearsPersistAcrossStoreInstances() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("test.sqlite")

        do {
            let store = ScratchStore(storeURL: { url })
            store.load()
            #expect(store.isLoaded)
            #expect(store.text.isEmpty)
            store.setText("Hello\nworld")
            #expect(!store.saveFailed)
        }

        do {
            let reopened = ScratchStore(storeURL: { url })
            reopened.load()
            #expect(reopened.text == "Hello\nworld")
            reopened.setText("")
            #expect(!reopened.saveFailed)
        }

        let cleared = ScratchStore(storeURL: { url })
        cleared.load()
        #expect(cleared.isLoaded)
        #expect(cleared.text.isEmpty)
    }

    @Test func storeEnablesHistoryAndUsesAnOptionalSchema() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("test.sqlite")
        let persistence = try PagePersistence(storeURL: url)

        let description = try #require(persistence.container.persistentStoreDescriptions.first)
        #expect(description.url == url)
        #expect(description.options[NSPersistentHistoryTrackingKey] as? Bool == true)
        #expect(description.options[NSPersistentStoreRemoteChangeNotificationPostOptionKey] as? Bool == true)
        let model = persistence.container.managedObjectModel
        #expect(Set(model.entities.compactMap(\.name)) == ["Scratch", "Clip"])
        for entity in model.entities {
            #expect(entity.uniquenessConstraints.isEmpty)
            #expect(entity.attributesByName.values.allSatisfy { $0.isOptional || $0.defaultValue != nil })
        }
    }
}
