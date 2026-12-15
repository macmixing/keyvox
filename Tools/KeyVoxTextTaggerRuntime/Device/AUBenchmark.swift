import Foundation

/// Owned by the temporary TranscriptionAUMessageChannel. Keep synchronous
/// exchanges short and all model work off the AU's message thread.
final class AUBenchmark: @unchecked Sendable {
    private let lock = NSLock()
    private var run: String?
    private var outcome: Result<String, Error>?

    func reply(to id: String, kind: String?) -> [AnyHashable: Any] {
        lock.withLock {
            if run == nil, kind == "dictation" {
                run = id
                Task { @MainActor [self] in
                    let result: Result<String, Error>
                    do {
                        result = .success(try await AUDictationProbe.run())
                    } catch {
                        result = .failure(error)
                    }
                    lock.withLock { outcome = result }
                }
            } else if run == nil {
                run = id
                DispatchQueue.global(qos: .userInitiated).async { [self] in
                    let directory = TranscriptionAUServiceRegistry.containingAppBundleURL
                        .appendingPathComponent("text-tagger", isDirectory: true)
                    let result = Result {
                        let timing = try TaggerBenchmark.run(directory: directory)
                        let parity = try ParityProbe(directory: directory).run()
                        return timing + "\nTAGGER " + parity
                    }
                    lock.withLock { outcome = result }
                }
            }

            guard run == id else { return [:] }
            var reply: [AnyHashable: Any] = [
                BenchmarkRequest.run: id,
                BenchmarkRequest.pid: getpid(),
                BenchmarkRequest.bundle: Bundle.main.bundleIdentifier ?? "",
            ]
            switch outcome {
            case .success(let report): reply[BenchmarkRequest.result] = report
            case .failure(let error): reply[BenchmarkRequest.failure] = String(describing: error)
            case nil: break
            }
            return reply
        }
    }
}
