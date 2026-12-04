import SwiftUI

/// The Speak card's share button: a plain icon at its trailing edge that gives way to a spinner
/// while the audio file is being made. Its tap area is as wide as a round Speak control, and it
/// reaches past the row the button sits in by `topTapOutset` above and `bottomTapOutset` below
/// without taking up that room or moving the icon off the row's center.
struct TTSShareAudioButton: View {
    static let tapWidth = TTSTransportButton.diameter

    let isPreparing: Bool
    let topTapOutset: CGFloat
    let bottomTapOutset: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .trailing) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.yellow)
                    .opacity(isPreparing ? 0 : 1)

                if isPreparing {
                    NativeActivityIndicator(color: .systemYellow, style: .medium)
                        .frame(width: 18, height: 18)
                        .transition(.opacity)
                }
            }
            .frame(width: Self.tapWidth, alignment: .trailing)
            .frame(maxHeight: .infinity)
            .padding(.top, topTapOutset)
            .padding(.bottom, bottomTapOutset)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(!isPreparing)
        .padding(.top, -topTapOutset)
        .padding(.bottom, -bottomTapOutset)
        .animation(.easeInOut(duration: 0.2), value: isPreparing)
        .accessibilityLabel(String(localized: "Share Audio", comment: "VoiceOver label for the share button on the Home tab Speak Copied Text card, which shares the spoken audio as a file."))
    }
}
