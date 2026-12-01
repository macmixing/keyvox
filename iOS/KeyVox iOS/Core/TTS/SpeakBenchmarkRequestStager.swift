import Foundation

/// TEMPORARY benchmark hook: a device copy can only reach the app group's Library/Caches, so a
/// benchmark leaves its Speak request there and this moves it to where the Speak route reads it.
/// A benchmark launch never falls back to the clipboard.
nonisolated enum SpeakBenchmarkRequestStager {
    static var isBenchmarkLaunch: Bool {
        ProcessInfo.processInfo.environment["KEYVOX_BENCH_FAST_MODE"] != nil
    }

    static func stagePendingRequest() {
        guard isBenchmarkLaunch,
              let containerURL = SharedPaths.containerURL(),
              let requestURL = SharedPaths.ttsRequestURL() else { return }
        let stagedURL = containerURL.appendingPathComponent("Library/Caches/speak-bench-request.json")
        guard FileManager.default.fileExists(atPath: stagedURL.path) else {
            SpeakBenchmarkLog.write("no staged request")
            return
        }
        try? FileManager.default.createDirectory(
            at: requestURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? FileManager.default.removeItem(at: requestURL)
        do {
            try FileManager.default.moveItem(at: stagedURL, to: requestURL)
        } catch {
            SpeakBenchmarkLog.write("staging request failed \(error)")
        }
    }
}
