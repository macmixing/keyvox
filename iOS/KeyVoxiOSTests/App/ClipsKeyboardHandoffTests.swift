import Foundation
import KeyVoxClips
import Testing
@testable import KeyVox_iOS

@MainActor
struct ClipsKeyboardHandoffTests {
    @Test func handsTheStarredClipsAndScratchToTheKeyboardAsTheyChange() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("test.sqlite")
        let database = AppDatabase(storeURL: { url }, syncsWithICloud: false)
        let scratchStore = ScratchStore(database: database)
        let clipStore = ClipStore(database: database, scratchStore: scratchStore, consumeKeyboardOrder: { nil })
        var handed: [StarredClipsSnapshot] = []
        let handoff = ClipsKeyboardHandoff(clipStore: clipStore, scratchStore: scratchStore) { handed.append($0) }
        var expected: StarredClipsSnapshot {
            StarredClipsSnapshot(
                clips: clipStore.clips,
                starredOrder: clipStore.starredOrder,
                scratchText: scratchStore.text
            )
        }

        #expect(handed.isEmpty)

        handoff.handleAppDidBecomeActive()
        #expect(handed == [expected])

        var clip = clipStore.draft()
        clip.text = "Starred"
        clipStore.save(clip)
        clipStore.star(clip.id)
        #expect(handed.last == expected)
        #expect(handed.last?.clips.map(\.id) == [clip.id])

        scratchStore.setText("Scratch")
        #expect(handed.last == expected)
        #expect(handed.last?.scratchText == scratchStore.text)

        let handedCount = handed.count
        handoff.handleAppDidBecomeActive()
        #expect(handed.count == handedCount)
    }

    @Test func handsTypingToTheKeyboardOnlyOnceItIsSaved() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("test.sqlite")
        let database = AppDatabase(storeURL: { url }, syncsWithICloud: false)
        let scratchStore = ScratchStore(database: database)
        let clipStore = ClipStore(database: database, scratchStore: scratchStore, consumeKeyboardOrder: { nil })
        var handed: [StarredClipsSnapshot] = []
        let handoff = ClipsKeyboardHandoff(clipStore: clipStore, scratchStore: scratchStore) { handed.append($0) }
        handoff.handleAppDidBecomeActive()
        var clip = clipStore.draft()
        clip.text = "Starred"
        clipStore.save(clip)
        let handedCount = handed.count

        scratchStore.editText("Scratch")
        clip.text = "Starred, edited"
        clipStore.edit(clip)
        #expect(handed.count == handedCount)

        scratchStore.savePendingEdits()
        clipStore.savePendingEdits()
        #expect(handed.last?.scratchText == "Scratch")
        #expect(handed.last?.clips.map(\.text) == ["Starred, edited"])
    }
}
