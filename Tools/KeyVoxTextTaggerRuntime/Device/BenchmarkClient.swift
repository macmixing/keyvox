import AVFoundation
import AudioToolbox
import Foundation

enum BenchmarkClient {
    enum Failure: Error {
        case discoveryTimeout([OSType]), unexpectedProcess, missingReply, benchmarkTimeout
        case benchmark(String)
    }

    static func run(id: String, kind: String) async throws -> String {
        let description = TranscriptionAUContract.componentDescription
        let discoveryDeadline = ContinuousClock.now + .seconds(10)
        while AVAudioUnitComponentManager.shared().components(matching: description).isEmpty {
            guard ContinuousClock.now < discoveryDeadline else {
                var query = description
                query.componentSubType = 0
                let registered = AVAudioUnitComponentManager.shared().components(matching: query)
                throw Failure.discoveryTimeout(registered.map { $0.audioComponentDescription.componentSubType })
            }
            try await Task.sleep(for: .milliseconds(100))
        }
        let unit = try await AVAudioUnit.instantiate(with: description, options: [.loadOutOfProcess])
        defer { withExtendedLifetime(unit) {} }
        let channel = unit.auAudioUnit.messageChannel(for: TranscriptionAUContract.messageChannelName)
        let deadline = ContinuousClock.now + .seconds(kind == "dictation" ? 1_200 : 300)
        var process: Int32?
        while ContinuousClock.now < deadline {
            guard let reply = channel.callAudioUnit?([BenchmarkRequest.run: id, BenchmarkRequest.kind: kind]),
                  reply[BenchmarkRequest.run] as? String == id else { throw Failure.missingReply }
            guard let bundle = reply[BenchmarkRequest.bundle] as? String,
                  bundle == Bundle.main.bundleIdentifier! + ".transcription-au",
                  let pid = reply[BenchmarkRequest.pid] as? Int32,
                  pid > 0, pid != getpid(), pid == (process ?? pid) else {
                throw Failure.unexpectedProcess
            }
            process = pid
            if let error = reply[BenchmarkRequest.failure] as? String { throw Failure.benchmark(error) }
            if let report = reply[BenchmarkRequest.result] as? String {
                return "run=\(id) hostPID=\(getpid()) auPID=\(pid) au=\(bundle)\n\(report)"
            }
            try await Task.sleep(for: .milliseconds(250))
        }
        throw Failure.benchmarkTimeout
    }
}
