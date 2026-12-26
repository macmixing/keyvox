import AVFoundation
import Testing
@testable import KeyVox_iOS

struct CaptureAudioConverterTests {
    @Test(arguments: [48000.0, 44100, 24000, 16000])
    func convertingBeforeTheAudioIsHandedOverLeavesTheRecordingAsItWas(sampleRate: Double) throws {
        let converter = CaptureAudioConverter()
        let convertedByExtension = AudioCaptureAccumulator()
        let convertedByKeyboard = AudioCaptureAccumulator()
        // As at the start of every dictation; the speech detector starts from a known state only then.
        convertedByExtension.reset()
        convertedByKeyboard.reset()

        for index in 0..<100 {
            let chunk = Self.chunk(index, sampleRate: sampleRate)
            let captured = try #require(AVAudioPCMBuffer(monoSamples: chunk, sampleRate: sampleRate))
            let converted = try #require(converter.convert(captured, to: AudioCaptureTuning.outputFormat))
            let handedOver = try #require(
                AVAudioPCMBuffer(
                    monoSamples: converted.monoSamples,
                    sampleRate: AudioCaptureTuning.outputFormat.sampleRate
                )
            )
            let expectedLevel = Self.process(captured, with: convertedByExtension)?.level
            #expect(Self.process(handedOver, with: convertedByKeyboard)?.level == expectedLevel)
        }

        let expected = convertedByExtension.snapshot().samples
        #expect(expected.isEmpty == false)
        #expect(convertedByKeyboard.snapshot().samples == expected)
    }

    private static func chunk(_ index: Int, sampleRate: Double) -> Data {
        let frameCount = 2048
        let samples = (0..<frameCount).map { frame in
            let time = Double(index * frameCount + frame) / sampleRate
            return Float(0.3 * sin(2 * .pi * 220 * time) + 0.1 * sin(2 * .pi * 9100 * time))
        }
        return samples.withUnsafeBytes { Data($0) }
    }

    private static func process(
        _ buffer: AVAudioPCMBuffer,
        with accumulator: AudioCaptureAccumulator
    ) -> KeyVox_iOS.CaptureMeterUpdate? {
        accumulator.process(
            inputBuffer: buffer,
            outputFormat: AudioCaptureTuning.outputFormat,
            deadSignalPeakThreshold: AudioCaptureTuning.deadSignalPeakThreshold,
            activeSignalRMSThreshold: AudioCaptureTuning.activeSignalRMSThreshold,
            visualActiveSignalThresholdMultiplier: AudioCaptureTuning.visualActiveSignalThresholdMultiplier,
            deadStateHoldDuration: AudioCaptureTuning.deadStateHoldDuration,
            visualActiveStateHoldDuration: AudioCaptureTuning.visualActiveStateHoldDuration
        )
    }
}
