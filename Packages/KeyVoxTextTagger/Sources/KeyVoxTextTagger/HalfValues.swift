import CTextTaggerMath

/// Reads stored half-precision values as `Float` without Swift's `Float16`,
/// which Intel Macs do not provide.
struct HalfValues {
    let bits: UnsafePointer<UInt16>

    subscript(index: Int) -> Float {
        kv_half(bits, Int32(index))
    }
}
