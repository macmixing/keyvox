import Foundation

/// One run per AU instance. Repeating the same request polls its result.
enum BenchmarkRequest {
    static let run = "benchmarkRun"
    /// `tagger` times the tagger; `dictation` speaks the bundled clips into the AU's dictation session.
    static let kind = "kind"
    static let pid = "pid"
    static let bundle = "bundle"
    static let result = "result"
    static let failure = "failure"
}
