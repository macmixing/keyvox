import Foundation
import KeyVoxTTS

/// TEMPORARY benchmark logger: appends timing lines to Library/Caches/speak-bench.log in the app
/// group, the one place on a device they can be copied from.
enum SpeakAUBenchmarkLog {
    static func installPackageHandler() {
        KeyVoxTTSDiagnostics.logHandler = { write($0) }
    }

    static func write(_ message: String) {
        guard let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: "group.com.cueit.keyvox"
        ) else { return }
        let directory = container.appendingPathComponent("Library/Caches", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let path = directory.appendingPathComponent("speak-bench.log").path
        let line = String(format: "%.3f", Date().timeIntervalSince1970) + " [au t\(ProcessInfo.processInfo.thermalState.rawValue)] " + message + "\n"
        let descriptor = open(path, O_WRONLY | O_APPEND | O_CREAT, 0o644)
        guard descriptor >= 0 else { return }
        _ = line.utf8CString.withUnsafeBufferPointer { Darwin.write(descriptor, $0.baseAddress, $0.count - 1) }
        close(descriptor)
    }

    static func footprintMegabytes() -> String {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return "?" }
        return String(format: "%.0f", Double(info.phys_footprint) / 1_048_576)
    }
}
