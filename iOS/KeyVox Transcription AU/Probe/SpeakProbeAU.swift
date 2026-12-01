import AVFoundation
import AudioToolbox
import Foundation
import KeyVoxTTS

/// TEMPORARY experiment: a generator Audio Unit that renders a quiet pulsing tone, logs a heartbeat
/// with a GPU check every second, and answers the keyboard's status messages.
final class SpeakProbeAU: AUAudioUnit {
    static let messageChannelName = "com.cueit.keyvox.speak-probe"

    private var outputBusArray: AUAudioUnitBusArray!
    private let renderState = SpeakProbeRenderState()
    private lazy var probeChannel = SpeakProbeMessageChannel(renderState: renderState)
    private var heartbeat: DispatchSourceTimer?
    private var observers: [NSObjectProtocol] = []

    override init(
        componentDescription: AudioComponentDescription,
        options: AudioComponentInstantiationOptions = []
    ) throws {
        try super.init(componentDescription: componentDescription, options: options)
        let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!
        outputBusArray = AUAudioUnitBusArray(
            audioUnit: self,
            busType: .output,
            busses: [try AUAudioUnitBus(format: format)]
        )
        maximumFramesToRender = 4_096
        SpeakProbeLog.write("speak probe AU init; first GPU check: \(SpeakProbeGPU.run())")
        observeHostLifecycle()
        startHeartbeat()
    }

    deinit {
        heartbeat?.cancel()
        observers.forEach(NotificationCenter.default.removeObserver)
        SpeakProbeLog.write("speak probe AU deinit")
    }

    override var outputBusses: AUAudioUnitBusArray { outputBusArray }

    override func allocateRenderResources() throws {
        try super.allocateRenderResources()
        let format = outputBusArray[0].format
        renderState.prepare(
            sampleRate: format.sampleRate,
            channelCount: Int(format.channelCount),
            maximumFrames: Int(maximumFramesToRender)
        )
        SpeakProbeLog.write("allocateRenderResources sampleRate=\(format.sampleRate) channels=\(format.channelCount)")
    }

    override func deallocateRenderResources() {
        super.deallocateRenderResources()
        SpeakProbeLog.write("deallocateRenderResources")
    }

    override var internalRenderBlock: AUInternalRenderBlock {
        let renderState = renderState
        return { _, _, frameCount, _, outputData, _, _ in
            renderState.render(frameCount: Int(frameCount), into: outputData)
            return noErr
        }
    }

    override func messageChannel(for channelName: String) -> any AUMessageChannel {
        guard channelName == Self.messageChannelName else {
            return super.messageChannel(for: channelName)
        }
        return probeChannel
    }

    private func startHeartbeat() {
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "com.cueit.keyvox.speak-probe.heartbeat"))
        var lastFrames: Int64 = 0
        timer.schedule(deadline: .now() + 1, repeating: 1)
        timer.setEventHandler { [renderState] in
            let frames = renderState.renderedFrames
            let delta = frames - lastFrames
            lastFrames = frames
            SpeakProbeLog.write(
                "heartbeat renderedFrames=\(frames) delta=\(delta) secondsSinceRender=\(String(format: "%.2f", renderState.secondsSinceLastRender)) \(SpeakProbeGPU.run())"
            )
        }
        timer.resume()
        heartbeat = timer
    }

    private func observeHostLifecycle() {
        let names: [Notification.Name] = [
            .NSExtensionHostDidEnterBackground,
            .NSExtensionHostWillEnterForeground,
            .NSExtensionHostWillResignActive,
            .NSExtensionHostDidBecomeActive,
        ]
        observers = names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { _ in
                SpeakProbeLog.write("notification \(name.rawValue) \(SpeakProbeGPU.run())")
            }
        }
    }
}

/// TEMPORARY experiment: the tone and the render counters, touched from the render thread.
final class SpeakProbeRenderState: @unchecked Sendable {
    private(set) var renderedFrames: Int64 = 0
    private var lastRenderTime = CFAbsoluteTimeGetCurrent()
    private var sampleRate: Double = 48_000
    private var phase: Double = 0
    private var elapsedFrames: Int64 = 0
    private var scratch: [UnsafeMutablePointer<Float>] = []
    private var scratchFrames = 0

    var secondsSinceLastRender: Double {
        CFAbsoluteTimeGetCurrent() - lastRenderTime
    }

    func prepare(sampleRate: Double, channelCount: Int, maximumFrames: Int) {
        self.sampleRate = sampleRate
        scratch.forEach { $0.deallocate() }
        scratch = (0..<channelCount).map { _ in UnsafeMutablePointer<Float>.allocate(capacity: maximumFrames) }
        scratchFrames = maximumFrames
    }

    func render(frameCount: Int, into outputData: UnsafeMutablePointer<AudioBufferList>) {
        let buffers = UnsafeMutableAudioBufferListPointer(outputData)
        for index in buffers.indices where buffers[index].mData == nil && index < scratch.count && frameCount <= scratchFrames {
            buffers[index].mData = UnsafeMutableRawPointer(scratch[index])
        }
        let increment = 2 * Double.pi * 440 / sampleRate
        let halfSecond = Int64(sampleRate / 2)
        for frame in 0..<frameCount {
            let audible = ((elapsedFrames + Int64(frame)) / halfSecond) % 2 == 0
            let sample = audible ? Float(sin(phase) * 0.08) : 0
            phase += increment
            if phase > 2 * Double.pi { phase -= 2 * Double.pi }
            for buffer in buffers {
                guard let data = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
                data[frame] = sample
            }
        }
        for index in buffers.indices {
            buffers[index].mDataByteSize = UInt32(frameCount * MemoryLayout<Float>.stride)
        }
        elapsedFrames += Int64(frameCount)
        renderedFrames += Int64(frameCount)
        lastRenderTime = CFAbsoluteTimeGetCurrent()
    }
}

/// TEMPORARY experiment: answers status messages and runs the app's Speak requests.
final class SpeakProbeMessageChannel: NSObject, AUMessageChannel {
    var callHostBlock: CallHostBlock?
    private let renderState: SpeakProbeRenderState
    private let synthesis = SpeakSynthesisSession()

    init(renderState: SpeakProbeRenderState) {
        self.renderState = renderState
    }

    func callAudioUnit(_ message: [AnyHashable: Any]) -> [AnyHashable: Any] {
        switch message["command"] as? String {
        case "status":
            return [
                "frames": NSNumber(value: renderState.renderedFrames),
                "gpu": SpeakProbeGPU.run(),
            ]
        case "ttsStart":
            guard let requestID = message["requestID"] as? String,
                  let text = message["text"] as? String,
                  let voiceID = message["voice"] as? String else {
                return ["accepted": false]
            }
            let fastModeEnabled = message["fast"] as? Bool ?? true
            return ["accepted": synthesis.start(
                requestID: requestID,
                text: text,
                voiceID: voiceID,
                fastModeEnabled: fastModeEnabled
            )]
        case "ttsPoll":
            guard let requestID = message["requestID"] as? String else { return [:] }
            let result = synthesis.poll(requestID: requestID)
            var reply: [AnyHashable: Any] = [
                "frames": result.frames.map(Self.encode),
                "done": result.isDone,
            ]
            if let failure = result.failure {
                reply["failure"] = failure
            }
            return reply
        case "ttsCancel":
            if let requestID = message["requestID"] as? String {
                synthesis.cancel(requestID: requestID)
            }
            return ["accepted": true]
        default:
            return [:]
        }
    }

    private static func encode(_ frame: KeyVoxTTSAudioFrame) -> [String: Any] {
        var encoded: [String: Any] = [
            "samples": frame.samples.withUnsafeBufferPointer { Data(buffer: $0) },
            "frameIndex": frame.frameIndex,
            "chunkIndex": frame.chunkIndex,
            "chunkCount": frame.chunkCount,
            "final": frame.isChunkFinalBatch,
            "debugID": frame.chunkDebugID,
            "remaining": frame.estimatedRemainingSampleCount,
        ]
        if let generated = frame.chunkGeneratedSampleCount {
            encoded["generated"] = generated
        }
        if let duration = frame.chunkGenerationDurationSeconds {
            encoded["duration"] = duration
        }
        return encoded
    }
}
