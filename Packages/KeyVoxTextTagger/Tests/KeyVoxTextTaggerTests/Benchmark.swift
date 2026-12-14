#if canImport(Darwin)
import Darwin
import Foundation
import KeyVoxCore
import KeyVoxTextTagger

enum TaggerBenchmark {
    private struct Sample: Decodable {
        let text, stress: String
    }

    private struct Memory {
        let heap, footprint: Int

        init() throws {
            var stats = malloc_statistics_t()
            malloc_zone_statistics(nil, &stats)
            heap = Int(stats.size_in_use)
            var vm = task_vm_info_data_t()
            var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: vm) / MemoryLayout<integer_t>.stride)
            let status = withUnsafeMutablePointer(to: &vm) {
                $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                    task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
                }
            }
            guard status == KERN_SUCCESS else { throw CocoaError(.fileReadUnknown) }
            footprint = Int(vm.phys_footprint)
        }
    }

    private final class Peak: @unchecked Sendable {
        private let queue = DispatchQueue(label: "TaggerBenchmark.Memory")
        private let timer: DispatchSourceTimer
        private var heap = 0, footprint = 0
        private let baseline: Memory

        init() throws {
            timer = DispatchSource.makeTimerSource(queue: queue)
            baseline = try Memory()
            timer.setEventHandler { [weak self] in
                guard let self, let sample = try? Memory() else { return }
                self.record(sample)
            }
            timer.schedule(deadline: .now(), repeating: .microseconds(250), leeway: .microseconds(25))
            timer.resume()
        }

        private func record(_ sample: Memory) {
            heap = max(heap, sample.heap - baseline.heap)
            footprint = max(footprint, sample.footprint - baseline.footprint)
        }

        func finish() throws -> (Int, Int) {
            timer.cancel()
            return try queue.sync {
                record(try Memory())
                return (heap, footprint)
            }
        }

        deinit { timer.cancel() }
    }

    static func run(directory: URL) throws -> String {
        let reference = try Data(contentsOf: directory.appendingPathComponent("reference.json"))
        let sample = try JSONDecoder().decode(Sample.self, from: reference)
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.fileSizeKey])
        let mapped = try files.filter { ["kvdt", "bin", "txt"].contains($0.pathExtension) && $0.lastPathComponent != "gemm.bin" }
            .reduce(0) { try $0 + $1.resourceValues(forKeys: [.fileSizeKey]).fileSize! }
        let peak = try Peak()
        guard let model = DictationTextTagger.load(directory: directory) as? DictationTextTagger else {
            throw CocoaError(.fileReadCorruptFile)
        }
        // Every sentence break counts as a chunk join, the most work a dictation can ask for.
        func input(_ text: String) -> DictationTextTaggerInput {
            .joiningEveryBreak(text, localeContext: DictationLocaleContext(asrLanguageCode: "en"),
                               engine: .whisper, includesApostrophe: model.includesApostrophe)
        }
        let short = input(sample.text), long = input(sample.stress)
        let extended = input(Array(repeating: sample.text, count: 120).joined(separator: " "))
        for _ in 0..<5 { _ = autoreleasepool { model.tag(short) } }
        for _ in 0..<3 { _ = autoreleasepool { model.tag(long) } }
        _ = autoreleasepool { model.tag(extended) }
        let (heap, footprint) = try peak.finish()
        var times = [Double]()
        for _ in 0..<100 {
            let start = DispatchTime.now().uptimeNanoseconds
            _ = autoreleasepool { model.tag(short) }
            times.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
        }
        times.sort()
        let median = (times[49] + times[50])/2, p95 = times[94]
        let passed = mapped <= 20_000_000 && heap <= 8_000_000 && footprint <= 30_000_000 && median <= 20 && p95 <= 40
        return "mapped=\(mapped) heap=\(heap) footprint=\(footprint) median_ms=\(median) p95_ms=\(p95) passed=\(passed)"
    }
}
#endif
