import AVFoundation
import AudioToolbox

/// An Audio Unit that renders no audio: the app hosts it for its message channel, which runs
/// KeyVox Speak synthesis on the GPU in this extension's process.
final class SpeakAU: AUAudioUnit {
    private var outputBusArray: AUAudioUnitBusArray!
    private let speakMessageChannel = SpeakAUMessageChannel(service: .shared)

    override init(
        componentDescription: AudioComponentDescription,
        options: AudioComponentInstantiationOptions = []
    ) throws {
        try super.init(componentDescription: componentDescription, options: options)
        let format = AVAudioFormat(standardFormatWithSampleRate: 24_000, channels: 1)!
        outputBusArray = AUAudioUnitBusArray(
            audioUnit: self,
            busType: .output,
            busses: [try AUAudioUnitBus(format: format)]
        )
        SpeakAUBenchmarkLog.write("SpeakAU init pid=\(getpid())")
    }

    deinit {
        SpeakAUBenchmarkLog.write("SpeakAU deinit pid=\(getpid())")
    }

    override var outputBusses: AUAudioUnitBusArray { outputBusArray }

    override var internalRenderBlock: AUInternalRenderBlock {
        { _, _, _, _, _, _, _ in kAudioUnitErr_NoConnection }
    }

    override func messageChannel(for channelName: String) -> any AUMessageChannel {
        guard channelName == SpeakAUContract.messageChannelName else {
            return super.messageChannel(for: channelName)
        }
        return speakMessageChannel
    }
}
