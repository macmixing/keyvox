import Foundation

/// Keeps the live meter file open and overwrites its packet in place, since the meter updates with
/// every audio buffer and replacing the file each time costs far more than the packet itself.
nonisolated final class KeyVoxLiveMeterFileWriter: @unchecked Sendable {
    private let fileURL: () -> URL?
    private let lock = NSLock()
    private var fileDescriptor: Int32?
    private var sequence: UInt32 = 0
    private var isCreatingFile = false
    private var packetAwaitingFile: Data?

    init(fileURL: @escaping () -> URL?) {
        self.fileURL = fileURL
    }

    deinit {
        close()
    }

    /// Writes the packet made for the next sequence number. The lock is never held while the file is
    /// created, so the audio thread does not wait for that: a packet made meanwhile is left for the
    /// creating thread to write.
    func write(_ makePacket: (UInt32) -> Data) {
        let packetNeedingFile: Data? = lock.withLock {
            sequence &+= 1
            let packet = makePacket(sequence)
            if isCreatingFile {
                packetAwaitingFile = packet
                return nil
            }
            if overwriteFile(with: packet) { return nil }
            isCreatingFile = true
            return packet
        }
        guard let packetNeedingFile else { return }

        let createdDescriptor = createFile(with: packetNeedingFile)

        lock.withLock {
            isCreatingFile = false
            fileDescriptor = createdDescriptor
            if let packetAwaitingFile {
                _ = overwriteFile(with: packetAwaitingFile)
            }
            packetAwaitingFile = nil
        }
    }

    func close() {
        lock.withLock { closeFile() }
    }

    /// Fails once the file has been deleted or replaced, which either process may do at any time:
    /// the open file then has no name left for the keyboard to read it by.
    private func overwriteFile(with packet: Data) -> Bool {
        guard let fileDescriptor else { return false }

        var status = stat()
        if fstat(fileDescriptor, &status) == 0,
           status.st_nlink > 0,
           packet.withUnsafeBytes({ pwrite(fileDescriptor, $0.baseAddress, $0.count, 0) }) == packet.count {
            return true
        }

        closeFile()
        return false
    }

    /// The file appears with its first packet already in it, so a reader never finds it empty.
    private func createFile(with packet: Data) -> Int32? {
        guard let url = fileURL(),
              (try? packet.write(to: url, options: .atomic)) != nil else {
            return nil
        }

        let descriptor = open(url.path, O_WRONLY)
        return descriptor >= 0 ? descriptor : nil
    }

    private func closeFile() {
        guard let fileDescriptor else { return }
        Darwin.close(fileDescriptor)
        self.fileDescriptor = nil
    }
}
