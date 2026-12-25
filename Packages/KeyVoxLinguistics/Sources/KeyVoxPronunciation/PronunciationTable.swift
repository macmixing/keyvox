import Foundation

/// An index of a pronunciation file whose words are already in the form lookups use. Memory holds
/// only where each word's line starts; the text stays in the mapped file.
struct PronunciationTable: Sendable {
    private typealias Bytes = UnsafeBufferPointer<UInt8>

    private static let emptySlot = UInt32.max
    private static let tab = UInt8(ascii: "\t")
    private static let newline = UInt8(ascii: "\n")
    private static let signatureBytes = UInt8(ascii: "!")...UInt8(ascii: "~")

    private let file: Data
    /// Line offsets, open-addressed by word hash. The count is a power of two, and at least a
    /// third of the slots are empty, so every probe ends.
    private let slots: [UInt32]

    /// Nil when the file cannot be read, or when a line is not a normalized word, a tab, and a
    /// signature without spaces, and so needs parsing.
    init?(contentsOf url: URL) {
        guard let file = try? Data(contentsOf: url, options: .mappedIfSafe),
              file.count < Int(Self.emptySlot),
              let slots = file.withUnsafeBytes({ Self.lineSlots($0.bindMemory(to: UInt8.self)) }) else { return nil }
        self.file = file
        self.slots = slots
    }

    func pronunciation(for word: String) -> String? {
        var word = word
        return word.withUTF8 { word in
            // Anything else could match text that runs across a tab or a line end.
            guard word.allSatisfy(DictionaryTextNormalization.isTokenByte) else { return nil }
            return file.withUnsafeBytes { file in
                let file = file.bindMemory(to: UInt8.self)
                let lineStart = slots.withUnsafeBufferPointer { $0[Self.slot(for: word, in: file, slots: $0)] }
                guard lineStart != Self.emptySlot else { return nil }

                let signatureStart = Int(lineStart) + word.count + 1
                var signatureEnd = signatureStart
                while signatureEnd < file.count, file[signatureEnd] != Self.newline { signatureEnd += 1 }
                return String(decoding: Bytes(rebasing: file[signatureStart..<signatureEnd]), as: UTF8.self)
            }
        }
    }

    private static func lineSlots(_ file: Bytes) -> [UInt32]? {
        let lineCount = file.reduce(into: 1) { count, byte in count += byte == newline ? 1 : 0 }
        var slotCount = 2
        while slotCount * 2 < lineCount * 3 { slotCount *= 2 }
        var slots = [UInt32](repeating: emptySlot, count: slotCount)

        let isIndexed = slots.withUnsafeMutableBufferPointer { slots in
            var lineStart = 0
            while lineStart < file.count {
                var wordEnd = lineStart
                while wordEnd < file.count, DictionaryTextNormalization.isTokenByte(file[wordEnd]) { wordEnd += 1 }
                guard wordEnd < file.count else { return false }
                if wordEnd == lineStart, file[wordEnd] == newline {
                    lineStart += 1
                    continue
                }
                guard wordEnd > lineStart, file[wordEnd] == tab else { return false }

                var lineEnd = wordEnd + 1
                while lineEnd < file.count, signatureBytes.contains(file[lineEnd]) { lineEnd += 1 }
                guard lineEnd > wordEnd + 1, lineEnd == file.count || file[lineEnd] == newline else { return false }

                // A repeated word finds its earlier line's slot, so its last line wins.
                let word = Bytes(rebasing: file[lineStart..<wordEnd])
                slots[slot(for: word, in: file, slots: UnsafeBufferPointer(slots))] = UInt32(lineStart)
                lineStart = lineEnd + 1
            }
            return true
        }
        return isIndexed ? slots : nil
    }

    /// The slot holding `word`'s line, or the empty slot where it belongs.
    private static func slot(for word: Bytes, in file: Bytes, slots: UnsafeBufferPointer<UInt32>) -> Int {
        let mask = slots.count - 1
        var slot = hash(word) & mask
        while slots[slot] != emptySlot, !line(at: Int(slots[slot]), in: file, isFor: word) {
            slot = (slot + 1) & mask
        }
        return slot
    }

    private static func line(at lineStart: Int, in file: Bytes, isFor word: Bytes) -> Bool {
        guard lineStart + word.count < file.count, file[lineStart + word.count] == tab else { return false }
        for index in word.indices where file[lineStart + index] != word[index] { return false }
        return true
    }

    /// FNV-1a, with its high bits folded in because the slot comes from the low ones.
    private static func hash(_ word: Bytes) -> Int {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in word { hash = (hash ^ UInt64(byte)) &* 0x0000_0100_0000_01b3 }
        return Int(truncatingIfNeeded: hash ^ (hash >> 32))
    }
}
