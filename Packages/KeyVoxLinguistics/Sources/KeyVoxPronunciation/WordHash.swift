/// 64-bit FNV-1a, which is the same on every platform and run, so resource files can hold it.
enum WordHash {
    static func value<Bytes: Sequence>(of word: Bytes) -> UInt64 where Bytes.Element == UInt8 {
        word.reduce(0xcbf2_9ce4_8422_2325) { ($0 ^ UInt64($1)) &* 0x0000_0100_0000_01b3 }
    }
}
