import SwiftUI

@main
struct BenchmarkHost: App {
    @State private var status = "Launch with benchmark or dictation and a run UUID."

    var body: some Scene {
        WindowGroup {
            ScrollView { Text(status).textSelection(.enabled) }
                .task {
                    let arguments = CommandLine.arguments
                    guard let flag = arguments.firstIndex(where: { ["benchmark", "dictation"].contains($0) }),
                          let id = arguments.dropFirst(flag + 1).first,
                          UUID(uuidString: id) != nil else { return }
                    let kind = arguments[flag] == "dictation" ? "dictation" : "tagger"
                    status = "Running \(id)"
                    UIApplication.shared.isIdleTimerDisabled = true
                    defer { UIApplication.shared.isIdleTimerDisabled = false }
                    let report: String
                    do {
                        report = try await BenchmarkClient.run(id: id, kind: kind)
                    } catch {
                        report = "ERROR run=\(id) \(error)"
                    }

                    let log = URL.cachesDirectory.appendingPathComponent("\(id).log")
                    do {
                        try report.write(to: log, atomically: true, encoding: .utf8)
                        status = "Saved \(log.lastPathComponent)\n\(report)"
                    } catch {
                        status = "Log write failed \(error)\n\(report)"
                    }
                }
        }
    }
}
