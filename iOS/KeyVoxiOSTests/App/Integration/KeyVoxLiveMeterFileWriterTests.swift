import Foundation
import Testing
@testable import KeyVox_iOS

struct KeyVoxLiveMeterFileWriterTests {
    @Test func overwritesTheSameFileWithEachPacket() throws {
        try withMeterFile { url in
            let writer = KeyVoxLiveMeterFileWriter(fileURL: { url })

            writer.write(packet)
            let created = try fileNumber(of: url)
            try #expect(Data(contentsOf: url) == packet(1))

            writer.write(packet)
            try #expect(Data(contentsOf: url) == packet(2))
            try #expect(fileNumber(of: url) == created)
        }
    }

    @Test func createsTheFileAgainOnTheNextWriteAfterItIsDeletedOrReplaced() throws {
        try withMeterFile { url in
            let writer = KeyVoxLiveMeterFileWriter(fileURL: { url })
            writer.write(packet)

            try FileManager.default.removeItem(at: url)
            writer.write(packet)
            try #expect(Data(contentsOf: url) == packet(2))

            try packet(0).write(to: url, options: .atomic)
            writer.write(packet)
            try #expect(Data(contentsOf: url) == packet(3))
        }
    }

    @Test func writesAgainAfterClosing() throws {
        try withMeterFile { url in
            let writer = KeyVoxLiveMeterFileWriter(fileURL: { url })
            writer.write(packet)

            writer.close()
            writer.write(packet)
            try #expect(Data(contentsOf: url) == packet(2))
        }
    }

    @Test func writesOnceTheContainerIsAvailable() throws {
        try withMeterFile { url in
            var availableURL: URL?
            let writer = KeyVoxLiveMeterFileWriter(fileURL: { availableURL })
            writer.write(packet)
            #expect(FileManager.default.fileExists(atPath: url.path) == false)

            availableURL = url
            writer.write(packet)
            try #expect(Data(contentsOf: url) == packet(2))
        }
    }

    @Test func concurrentWritesLeaveTheNewestPacket() throws {
        try withMeterFile { url in
            let writer = KeyVoxLiveMeterFileWriter(fileURL: { url })
            let writeCount = 1_000

            DispatchQueue.concurrentPerform(iterations: writeCount) { _ in
                writer.write(packet)
            }

            try #expect(Data(contentsOf: url) == packet(UInt32(writeCount)))
        }
    }

    private func packet(_ sequence: UInt32) -> Data {
        withUnsafeBytes(of: sequence.littleEndian) { Data($0) }
    }

    private func fileNumber(of url: URL) throws -> Int? {
        try FileManager.default.attributesOfItem(atPath: url.path)[.systemFileNumber] as? Int
    }

    private func withMeterFile(_ body: (URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try body(directory.appendingPathComponent("meter.bin", isDirectory: false))
    }
}
