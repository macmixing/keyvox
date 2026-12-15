import AVFoundation
import Foundation
import KeyVoxVoiceActivity

struct CaptureMeterUpdate: Equatable {
    let level: Float
    let signalState: LiveInputSignalState
}

struct AudioStreamSnapshot {
    let samples: [Float]
    let maxActiveSignalRunDuration: TimeInterval
    let hadNonDeadSignal: Bool
}

struct LiveCaptureMetrics {
    let duration: TimeInterval
    let hadMeaningfulSpeech: Bool
    let timeSinceLastMeaningfulSpeech: TimeInterval?
}

final class AudioCaptureAccumulator {
    private let queue = DispatchQueue(label: "AudioRecorder.captureAccumulator")
    private var converter: AVAudioConverter?
    private var audioData: [Float] = []
    private var lastNonDeadSignalTime: Date = .distantPast
    private var lastVisualActiveSignalTime: Date = .distantPast
    private var lastMeaningfulSpeechTime: Date = .distantPast
    private var visualMeterPreviousInput: Float = 0
    private var visualMeterPreviousOutput: Float = 0
    private var currentActiveSignalRunDuration: TimeInterval = 0
    private var maxActiveSignalRunDuration: TimeInterval = 0
    private var hadNonDeadSignal = false
    private lazy var liveSpeechDetector: LiveVoiceActivityDetector? = LiveVoiceActivityDetector()
    private var frameSink: (([Float]) -> Void)?

    /// Receives each block of converted frames as it is captured, until the next reset.
    func setFrameSink(_ sink: (([Float]) -> Void)?) {
        queue.sync { frameSink = sink }
    }

    func reset() {
        queue.sync {
            converter = nil
            frameSink = nil
            audioData.removeAll(keepingCapacity: true)
            lastNonDeadSignalTime = .distantPast
            lastVisualActiveSignalTime = .distantPast
            lastMeaningfulSpeechTime = .distantPast
            visualMeterPreviousInput = 0
            visualMeterPreviousOutput = 0
            currentActiveSignalRunDuration = 0
            maxActiveSignalRunDuration = 0
            hadNonDeadSignal = false
            liveSpeechDetector?.reset()
        }
    }

    func snapshot() -> AudioStreamSnapshot {
        queue.sync {
            AudioStreamSnapshot(
                samples: audioData,
                maxActiveSignalRunDuration: maxActiveSignalRunDuration,
                hadNonDeadSignal: hadNonDeadSignal
            )
        }
    }

    func liveMetrics(sampleRate: Double) -> LiveCaptureMetrics {
        queue.sync {
            let duration = sampleRate > 0 ? TimeInterval(Double(audioData.count) / sampleRate) : 0
            let hadMeaningfulSpeech = lastMeaningfulSpeechTime != .distantPast
            let timeSinceLastMeaningfulSpeech = hadMeaningfulSpeech
                ? Date().timeIntervalSince(lastMeaningfulSpeechTime)
                : nil
            return LiveCaptureMetrics(
                duration: duration,
                hadMeaningfulSpeech: hadMeaningfulSpeech,
                timeSinceLastMeaningfulSpeech: timeSinceLastMeaningfulSpeech
            )
        }
    }

    func process(
        inputBuffer: AVAudioPCMBuffer,
        outputFormat: AVAudioFormat,
        deadSignalPeakThreshold: Float,
        activeSignalRMSThreshold: Float,
        visualActiveSignalThresholdMultiplier: Float,
        deadStateHoldDuration: TimeInterval,
        visualActiveStateHoldDuration: TimeInterval
    ) -> CaptureMeterUpdate? {
        queue.sync {
            let sourceFormat = inputBuffer.format
            if converter == nil || shouldRebuildConverter(for: sourceFormat) {
                converter = AVAudioConverter(from: sourceFormat, to: outputFormat)
            }

            guard let converter else { return nil }

            let outputCapacity = AVAudioFrameCount(
                ceil(Double(inputBuffer.frameLength) * outputFormat.sampleRate / sourceFormat.sampleRate)
            ) + 1
            guard let convertedBuffer = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: outputCapacity) else {
                return nil
            }

            var conversionError: NSError?
            var providedInput = false
            let conversionStatus = converter.convert(to: convertedBuffer, error: &conversionError) { _, outStatus in
                if providedInput {
                    outStatus.pointee = .noDataNow
                    return nil
                }
                providedInput = true
                outStatus.pointee = .haveData
                return inputBuffer
            }

            guard conversionStatus != .error,
                  convertedBuffer.frameLength > 0,
                  let floatData = convertedBuffer.floatChannelData else {
                return nil
            }

            let frameCount = Int(convertedBuffer.frameLength)
            let frames = Array(UnsafeBufferPointer(start: floatData[0], count: frameCount))
            audioData.append(contentsOf: frames)
            frameSink?(frames)
            // Without the detector the meter follows loudness alone.
            let speechProbability = liveSpeechDetector?.append(frames) ?? 1
            let isSpeech = speechProbability >= VoiceActivityConfiguration.standard.threshold

            let visualMeterHighPassCutoffFrequency: Float = 120
            let sampleInterval = 1 / Float(outputFormat.sampleRate)
            let highPassTimeConstant = 1 / (2 * Float.pi * visualMeterHighPassCutoffFrequency)
            let highPassCoefficient = highPassTimeConstant / (highPassTimeConstant + sampleInterval)

            var sumSquares: Float = 0
            var visualSumSquares: Float = 0
            var peak: Float = 0
            var previousVisualInput = visualMeterPreviousInput
            var previousVisualOutput = visualMeterPreviousOutput
            for frame in frames {
                sumSquares += frame * frame

                let visualFrame = highPassCoefficient * (previousVisualOutput + frame - previousVisualInput)
                visualSumSquares += visualFrame * visualFrame
                previousVisualInput = frame
                previousVisualOutput = visualFrame

                let magnitude = abs(frame)
                if magnitude > peak {
                    peak = magnitude
                }
            }
            visualMeterPreviousInput = previousVisualInput
            visualMeterPreviousOutput = previousVisualOutput

            let rms = sqrt(sumSquares / Float(frameCount))
            let visualMeterRMS = sqrt(visualSumSquares / Float(frameCount))
            let frameDuration = TimeInterval(Double(convertedBuffer.frameLength) / outputFormat.sampleRate)

            let now = Date()
            if peak > deadSignalPeakThreshold {
                lastNonDeadSignalTime = now
                hadNonDeadSignal = true
            }
            if rms > activeSignalRMSThreshold {
                lastMeaningfulSpeechTime = now
                currentActiveSignalRunDuration += frameDuration
                if currentActiveSignalRunDuration > maxActiveSignalRunDuration {
                    maxActiveSignalRunDuration = currentActiveSignalRunDuration
                }
            } else {
                currentActiveSignalRunDuration = 0
            }

            let visualActiveThreshold = activeSignalRMSThreshold * visualActiveSignalThresholdMultiplier
            // Visual meter scaling only. This does not modify captured audio samples.
            // The meter moves with loudness only as far as the audio is likely speech.
            let visualRMS = max(visualMeterRMS - visualActiveThreshold, 0)
            let level = min(sqrt(visualRMS) * 2.7, 1) * speechProbability

            if visualMeterRMS > visualActiveThreshold, isSpeech {
                lastVisualActiveSignalTime = now
            }

            let isDead = now.timeIntervalSince(lastNonDeadSignalTime) > deadStateHoldDuration
            let isActive = now.timeIntervalSince(lastVisualActiveSignalTime) <= visualActiveStateHoldDuration
            let signalState: LiveInputSignalState = isDead ? .dead : (isActive ? .active : .quiet)
            return CaptureMeterUpdate(level: level, signalState: signalState)
        }
    }

    private func shouldRebuildConverter(for inputFormat: AVAudioFormat) -> Bool {
        guard let existingConverter = converter else { return true }

        let existingInput = existingConverter.inputFormat
        if existingInput.sampleRate != inputFormat.sampleRate { return true }
        if existingInput.channelCount != inputFormat.channelCount { return true }
        if existingInput.commonFormat != inputFormat.commonFormat { return true }
        if existingInput.isInterleaved != inputFormat.isInterleaved { return true }
        return false
    }
}
