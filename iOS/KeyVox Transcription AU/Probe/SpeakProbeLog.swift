import Foundation

/// TEMPORARY experiment logger: appends lines to Library/Caches/speak-probe.log in the app group.
enum SpeakProbeLog {
    static func write(_ message: String) {
        guard let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: "group.com.cueit.keyvox"
        ) else { return }
        let directory = container.appendingPathComponent("Library/Caches", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let path = directory.appendingPathComponent("speak-probe.log").path
        let line = String(format: "%.3f", Date().timeIntervalSince1970) + " [au pid=\(getpid())] " + message + "\n"
        let descriptor = open(path, O_WRONLY | O_APPEND | O_CREAT, 0o644)
        guard descriptor >= 0 else { return }
        _ = line.utf8CString.withUnsafeBufferPointer { Darwin.write(descriptor, $0.baseAddress, $0.count - 1) }
        close(descriptor)
    }
}
