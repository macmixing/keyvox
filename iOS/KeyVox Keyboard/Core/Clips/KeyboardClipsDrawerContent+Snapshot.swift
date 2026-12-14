import KeyVoxClips

extension KeyboardClipsDrawerView.Content {
    /// What the keyboard's Clips drawer shows of `snapshot`: the starred clips in the user's order
    /// with Scratch at its place among them, the first on a row of its own, which a long press and
    /// a drag reorder.
    init(snapshot: StarredClipsSnapshot) {
        var tiles = snapshot.clips.map { clip in
            KeyboardClipsDrawerTileView.Model(
                clipID: clip.id,
                icon: .clip(ClipLook(shape: clip.shape, color: clip.color)),
                name: nil,
                text: clip.text
            )
        }
        tiles.insert(.scratch(name: KeyboardClipsCopy.scratch, text: snapshot.scratchText), at: snapshot.scratchPlace)
        self.init(sections: [Section(tiles: tiles, leadsFullWidth: true, isReorderable: true)])
    }
}
