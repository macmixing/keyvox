import Foundation

extension KeyVoxTTSVoice {
    /// Gain, in decibels, the runtime applies to this voice's speech so every voice plays at the
    /// same loudness, -23 LUFS, with its peaks at least 1 dB below full scale. Measured from the
    /// runtime's own output over three takes of one passage per voice.
    public var playbackGainDecibels: Float {
        switch self {
        case .alba: return -4.1
        case .anna: return -3.0
        case .azelma: return 2.7
        case .caroDavy: return 1.8
        case .charles: return -1.5
        case .eponine: return 2.6
        case .fantine: return 1.4
        case .george: return -2.5
        case .jane: return -1.5
        case .javert: return 1.6
        case .keaton: return -3.0
        case .marius: return 2.7
        case .mary: return -2.9
        case .michael: return -1.7
        case .paul: return -3.0
        case .violet: return 1.1
        }
    }
}
