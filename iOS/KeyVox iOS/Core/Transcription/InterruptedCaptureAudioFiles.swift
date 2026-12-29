import Foundation

/// The audio of interrupted captures as raw samples, one file per capture in a directory of its own.
/// A file is written once under a new ID and never changed, so an ID can only ever mean one recording.
struct InterruptedCaptureAudioFiles {
    let fileManager: FileManager
    let directoryURL: URL

    func write(_ audioFrames: [Float], id: UUID) throws {
        if !fileManager.fileExists(atPath: directoryURL.path) {
            try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        }

        try audioFrames.withUnsafeBytes { samples in
            let data = samples.baseAddress.map {
                Data(
                    bytesNoCopy: UnsafeMutableRawPointer(mutating: $0),
                    count: samples.count,
                    deallocator: .none
                )
            } ?? Data()
            try data.write(to: fileURL(for: id), options: .atomic)
        }
    }

    func isComplete(id: UUID, frameCount: Int) -> Bool {
        let attributes = try? fileManager.attributesOfItem(atPath: fileURL(for: id).path)
        guard let byteCount = (attributes?[.size] as? NSNumber)?.intValue else { return false }

        let (frames, remainder) = byteCount.quotientAndRemainder(dividingBy: MemoryLayout<Float>.stride)
        return frames == frameCount && remainder == 0
    }

    /// Reads straight into the returned array, so the audio is in memory only once.
    func read(id: UUID, frameCount: Int) -> [Float]? {
        guard isComplete(id: id, frameCount: frameCount),
              let stream = InputStream(url: fileURL(for: id)) else {
            return nil
        }
        stream.open()
        defer { stream.close() }

        let byteCount = frameCount * MemoryLayout<Float>.stride
        var bytesRead = 0
        let audioFrames = [Float](unsafeUninitializedCapacity: frameCount) { buffer, initializedCount in
            if let bytes = UnsafeMutableRawPointer(buffer.baseAddress)?.assumingMemoryBound(to: UInt8.self) {
                while bytesRead < byteCount {
                    let count = stream.read(bytes + bytesRead, maxLength: byteCount - bytesRead)
                    guard count > 0 else { break }
                    bytesRead += count
                }
            }
            initializedCount = bytesRead / MemoryLayout<Float>.stride
        }
        return bytesRead == byteCount ? audioFrames : nil
    }

    func remove(id: UUID) {
        try? fileManager.removeItem(at: fileURL(for: id))
    }

    /// Also takes what an interrupted write left behind, because nothing else is kept in the directory.
    func removeAll(except keptID: UUID? = nil) {
        guard let keptID else {
            try? fileManager.removeItem(at: directoryURL)
            return
        }

        let keptName = fileURL(for: keptID).lastPathComponent
        for name in (try? fileManager.contentsOfDirectory(atPath: directoryURL.path)) ?? [] where name != keptName {
            try? fileManager.removeItem(at: directoryURL.appendingPathComponent(name))
        }
    }

    private func fileURL(for id: UUID) -> URL {
        directoryURL.appendingPathComponent("\(id.uuidString).pcm", isDirectory: false)
    }
}
