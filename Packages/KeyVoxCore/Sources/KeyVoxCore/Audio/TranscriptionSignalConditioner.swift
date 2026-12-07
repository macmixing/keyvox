import Foundation

enum TranscriptionSignalConditioner {
    static func amplifyLowSpeech(
        _ samples: [Float],
        peak: Float,
        peakGain: Float,
        targetPeak: Float,
        nominalGainLimit: Float
    ) -> [Float]? {
        // Estimate the envelope on 20 ms windows. The upper quantile excludes isolated impulses.
        let windowLength = 320
        let windowCount = samples.count / windowLength
        guard windowCount >= 10,
              peak.isFinite, peak > 0,
              peakGain.isFinite,
              nominalGainLimit.isFinite, nominalGainLimit > 0,
              targetPeak.isFinite, targetPeak > 0, targetPeak <= 1 else {
            return nil
        }

        var powers: [Float] = []
        powers.reserveCapacity(windowCount)
        for window in 0..<windowCount {
            let start = window * windowLength
            var power: Float = 0
            for sample in samples[start..<(start + windowLength)] where sample.isFinite {
                power += sample * sample
            }
            powers.append(power / Float(windowLength))
        }
        powers.sort()

        let floor = powers[windowCount / 5]
        let envelopeIndex = min(windowCount - 3, windowCount * 9 / 10)
        let envelope = powers[envelopeIndex]

        // Require appreciable modulation above the background and leave normal-level captures alone.
        let quietThreshold = targetPeak * 0.025
        guard envelope.isFinite,
              envelope > max(floor * 9, 0.000_000_005),
              envelope < quietThreshold * quietThreshold else {
            return nil
        }

        let gain = min(nominalGainLimit * 16, targetPeak / (15 * envelope.squareRoot()))
        guard gain.isFinite, gain > peakGain else { return nil }

        let knee = targetPeak * 0.75
        if peak * gain <= knee {
            return samples.map { sample in
                let finite = sample.isFinite ? sample : 0
                return finite * gain
            }
        }

        let headroom = targetPeak - knee
        return samples.map { sample in
            let finite = sample.isFinite ? sample : 0
            let amplified = finite * gain
            let excess = abs(amplified) - knee
            guard excess > 0 else { return amplified }
            let limited = knee + headroom * excess / (headroom + excess)
            return amplified < 0 ? -limited : limited
        }
    }
}
