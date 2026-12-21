import KeyVoxClips

extension ClipShape {
    func assetName(filled: Bool) -> String {
        let name = self == .musicNote ? "music-note" : rawValue
        return "keyvox-clip-" + name + (filled ? "" : "-outline")
    }
}
