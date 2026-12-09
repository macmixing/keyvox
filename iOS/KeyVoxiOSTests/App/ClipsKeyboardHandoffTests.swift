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
        let clipStore = ClipStore(database: database, consumeKeyboardOrder: { nil })
        let scratchStore = ScratchStore(database: database)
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
}
