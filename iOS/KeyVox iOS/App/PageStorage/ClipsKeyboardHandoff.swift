import Combine
import Foundation
import KeyVoxClips

/// Keeps the file the keyboard's Clips drawer reads current: the starred clips in their order and
/// Scratch's text, as the stores last saved them. It writes the file again whenever a saved starred
/// clip, the starred order, or Scratch's saved text changes, a change merged from another writer
/// included, once both stores have loaded. The keyboard never opens the page store, so the stores load when the app comes to the
/// front, which is also when an order the keyboard left is saved.
final class ClipsKeyboardHandoff {
    private let clipStore: ClipStore
    private let scratchStore: ScratchStore
    private let write: (StarredClipsSnapshot) -> Void
    private var lastWritten: StarredClipsSnapshot?
    private var changes: AnyCancellable?

    init(
        clipStore: ClipStore,
        scratchStore: ScratchStore,
        write: @escaping (StarredClipsSnapshot) -> Void = { KeyVoxIPCBridge.writeStarredClipsSnapshot($0) }
    ) {
        self.clipStore = clipStore
        self.scratchStore = scratchStore
        self.write = write
        changes = Publishers.CombineLatest3(clipStore.$clips, clipStore.$starredOrder, clipStore.$isLoaded)
            .combineLatest(Publishers.CombineLatest(scratchStore.$savedText, scratchStore.$isLoaded))
            .sink { [weak self] clips, scratch in
                guard clips.2, scratch.1 else { return }
                self?.hand(StarredClipsSnapshot(clips: clips.0, starredOrder: clips.1, scratchText: scratch.0))
            }
    }

    func handleAppDidBecomeActive() {
        clipStore.load()
        scratchStore.load()
    }

    private func hand(_ snapshot: StarredClipsSnapshot) {
        guard snapshot != lastWritten else { return }
        lastWritten = snapshot
        write(snapshot)
    }
}
