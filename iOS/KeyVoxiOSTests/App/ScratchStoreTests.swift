import CoreData
import Foundation
import KeyVoxSync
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
            let store = ScratchStore(database: AppDatabase(storeURL: { url }, syncsWithICloud: false))
            store.load()
            #expect(store.isLoaded)
            #expect(store.text.isEmpty)
            store.setText("Hello\nworld")
            #expect(!store.saveFailed)
        }

        do {
            let reopened = ScratchStore(database: AppDatabase(storeURL: { url }, syncsWithICloud: false))
            reopened.load()
            #expect(reopened.text == "Hello\nworld")
            reopened.setText("")
            #expect(!reopened.saveFailed)
        }

        let cleared = ScratchStore(database: AppDatabase(storeURL: { url }, syncsWithICloud: false))
        cleared.load()
        #expect(cleared.isLoaded)
        #expect(cleared.text.isEmpty)
    }

    @Test func newestScratchWinsAndTheOlderOneIsDeletedAfterAMerge() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("test.sqlite")

        // Two writers each create a Scratch before either sees the other's, as two devices can
        // before they first sync.
        let older = ScratchStore(database: AppDatabase(storeURL: { url }, syncsWithICloud: false))
        older.load()
        let newer = ScratchStore(database: AppDatabase(storeURL: { url }, syncsWithICloud: false))
        newer.load()
        older.setText("Older")
        newer.setText("Newer")

        try await waitUntil { older.text == "Newer" }
        #expect(newer.text == "Newer")
        #expect(!older.saveFailed)
        #expect(!newer.saveFailed)

        let context = try AppDatabase(storeURL: { url }, syncsWithICloud: false).open().viewContext
        #expect(try context.count(for: NSFetchRequest<NSFetchRequestResult>(entityName: "Scratch")) == 1)
    }

    @Test func scratchesWithTheSameDateLeaveTheSameOneEverywhereAfterAMerge() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("test.sqlite")

        // Two writers each create a blank Scratch for a starred position before either sees the
        // other's, so both carry the same modification date.
        let first = ScratchStore(database: AppDatabase(storeURL: { url }, syncsWithICloud: false))
        first.load()
        let second = ScratchStore(database: AppDatabase(storeURL: { url }, syncsWithICloud: false))
        second.load()
        first.setStarredPosition(1)
        second.setStarredPosition(3)
        first.savePendingEdits()
        second.savePendingEdits()

        try await waitUntil { first.starredPosition == second.starredPosition }
        #expect(first.starredPosition == 3)
        #expect(!first.saveFailed)
        #expect(!second.saveFailed)

        let context = try AppDatabase(storeURL: { url }, syncsWithICloud: false).open().viewContext
        #expect(try context.count(for: NSFetchRequest<NSFetchRequestResult>(entityName: "Scratch")) == 1)
    }

    @Test func scratchesEqualOnEveryKeyAreBothKeptAfterAMerge() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("test.sqlite")

        // Two writers each create the same blank Scratch for the same starred position before
        // either sees the other's, so the two match on date, position, and text.
        let first = ScratchStore(database: AppDatabase(storeURL: { url }, syncsWithICloud: false))
        first.load()
        let second = ScratchStore(database: AppDatabase(storeURL: { url }, syncsWithICloud: false))
        second.load()
        first.setStarredPosition(2)
        second.setStarredPosition(2)
        first.savePendingEdits()
        second.savePendingEdits()

        // Neither merge may delete the copy the other writer keeps.
        let context = try AppDatabase(storeURL: { url }, syncsWithICloud: false).open().viewContext
        let scratches = NSFetchRequest<NSFetchRequestResult>(entityName: "Scratch")
        let deadline = Date().addingTimeInterval(1)
        while Date() < deadline {
            #expect(try context.count(for: scratches) == 2)
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(first.starredPosition == 2)
        #expect(second.starredPosition == 2)
        #expect(!first.saveFailed)
        #expect(!second.saveFailed)
    }

    @Test func typingIsSavedOnceItPauses() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("test.sqlite")

        let store = ScratchStore(database: AppDatabase(storeURL: { url }, syncsWithICloud: false))
        store.load()
        store.editText("Typed")
        #expect(store.text == "Typed")
        #expect(store.savedText.isEmpty)

        try await waitUntil(timeout: TypingPauseSave.pause + 5) { store.savedText == "Typed" }
        #expect(!store.saveFailed)

        let reopened = ScratchStore(database: AppDatabase(storeURL: { url }, syncsWithICloud: false))
        reopened.load()
        #expect(reopened.text == "Typed")
    }

    private func waitUntil(timeout: TimeInterval = 5.0, condition: @escaping @MainActor () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() >= deadline {
                Issue.record("Timed out waiting for condition.")
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
    }
}
