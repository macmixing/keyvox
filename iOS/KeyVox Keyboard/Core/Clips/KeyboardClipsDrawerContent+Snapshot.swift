import KeyVoxClips

extension KeyboardClipsDrawerView.Content {
    /// What the keyboard's Clips drawer shows of `snapshot`: the starred clips in the user's order,
    /// the first on a row of its own, which a long press and a drag reorder; then Scratch, always
    /// last, on a row of its own.
    init(snapshot: StarredClipsSnapshot) {
        let clips = snapshot.clips.map { clip in
            KeyboardClipsDrawerTileView.Model(
                clipID: clip.id,
                icon: .symbol(clip.shape.symbolName),
                color: clip.color,
                name: nil,
                text: clip.text
            )
        }
        let scratch = KeyboardClipsDrawerTileView.Model(
            clipID: nil,
            icon: .asset("keyvox-scratch-mark"),
            color: nil,
            name: KeyboardClipsCopy.scratch,
            text: snapshot.scratchText
        )
        self.init(sections: [
            Section(tiles: clips, leadsFullWidth: true, isReorderable: true),
            Section(tiles: [scratch], leadsFullWidth: true, isReorderable: false),
        ])
    }
}
