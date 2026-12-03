import SwiftUI

/// The Speak mark: a speaker with the voice leaving it as one wave. The speaker never moves;
/// `waveAmplitude` sets how tall the wave stands, where 1 is the mark as drawn.
struct SpeakMarkView: View {
    var waveAmplitude: CGFloat = 1

    var body: some View {
        ZStack {
            SpeakMarkBodyShape()
            SpeakMarkWaveShape(amplitude: waveAmplitude)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}
