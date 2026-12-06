import Foundation

/// Peak and average loudness of some samples, in dB relative to full scale.
struct AudioLevel {
    /// Peaks at or above this are treated as clipped.
    static let clippingPeakDBFS = -0.1

    let peakDBFS: Double
    let rmsDBFS: Double

    var isClipped: Bool { peakDBFS >= Self.clippingPeakDBFS }

    init<Samples: Collection>(_ samples: Samples) where Samples.Element == Float {
        var peak: Float = 0
        var sumOfSquares = 0.0
        for sample in samples {
            peak = max(peak, abs(sample))
            sumOfSquares += Double(sample) * Double(sample)
        }
        let rms = samples.isEmpty ? 0 : (sumOfSquares / Double(samples.count)).squareRoot()
        peakDBFS = Self.decibels(Double(peak))
        rmsDBFS = Self.decibels(rms)
    }

    static func decibels(_ amplitude: Double) -> Double {
        20 * log10(max(amplitude, 1e-9))
    }
}
