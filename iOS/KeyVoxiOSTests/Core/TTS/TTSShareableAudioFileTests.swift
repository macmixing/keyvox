import AVFoundation
import Foundation
import Testing
@testable import KeyVox_iOS

struct TTSShareableAudioFileTests {
    @Test func madeFileHoldsAllTheAudioAsOneAACChannelAtItsSampleRate() throws {
        let sampleRate = 24_000.0
        let samples = (0..<Int(sampleRate * 2)).map { index in
            Float(sin(2 * Double.pi * 220 * Double(index) / sampleRate)) * 0.25
        }
        let audio = TTSShareableAudio(
            samples: samples,
            sampleRate: sampleRate,
            voiceName: nil,
            createdAt: Date(timeIntervalSince1970: 0)
        )
        let fileURL = try TTSShareableAudioFile.make(from: audio)
        defer { try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent()) }

        let file = try AVAudioFile(forReading: fileURL)
        #expect(file.fileFormat.streamDescription.pointee.mFormatID == kAudioFormatMPEG4AAC)
        #expect(file.fileFormat.sampleRate == audio.sampleRate)
        #expect(file.fileFormat.channelCount == 1)
        #expect(file.length == AVAudioFramePosition(audio.samples.count))
    }
}
