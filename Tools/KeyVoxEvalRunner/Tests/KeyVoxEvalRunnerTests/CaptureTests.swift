import Testing
@testable import KeyVoxEvalRunner

@Test func offsetsUseOriginalUTF16() {
    let segments = ["𝛔", "β", "γ"]
    let text = segments.joined(separator: "\n\n")
    #expect(Evaluation.seamOffsets(in: text) == [2, 5])
    #expect(Evaluation.seamOffsets(in: segments.joined(separator: " ")).isEmpty)
}

@Test func heldOutRequiresPanelMode() throws {
    let clip = Clip(id: "v", split: "test", audio: "wav/v.wav", sha256: "")
    #expect(throws: Failure.self) { try clip.validate(includeHeldOut: false) }
    try clip.validate(includeHeldOut: true)
}
