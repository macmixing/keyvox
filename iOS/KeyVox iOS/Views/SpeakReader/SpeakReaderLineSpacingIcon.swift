import SwiftUI

/// Three lines of text drawn as bars, as far apart as a line spacing sets them.
struct SpeakReaderLineSpacingIcon: View {
    let lineSpacing: SpeakReaderLineSpacing

    var body: some View {
        VStack(spacing: gap) {
            ForEach(0..<3, id: \.self) { _ in
                Capsule()
                    .frame(width: 16, height: 2)
            }
        }
    }

    private var gap: CGFloat {
        switch lineSpacing {
        case .compact: return 2
        case .regular: return 3.5
        case .relaxed: return 5
        }
    }
}
