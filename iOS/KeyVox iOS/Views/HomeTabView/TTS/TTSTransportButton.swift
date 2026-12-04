import SwiftUI

/// Speak's round transport button, which pauses, resumes, or replays, with the check mark badge
/// at its corner. The Speak card and the Speak reader's dock both show it.
struct TTSTransportButton: View {
    let symbolName: String
    let symbolWeight: Font.Weight
    let showsBadge: Bool
    let badgeColor: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(Color.yellow)

                Image(systemName: symbolName)
                    .font(.system(size: 22, weight: symbolWeight))
                    .foregroundStyle(.black)
            }
            .overlay(alignment: .topTrailing) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(badgeColor)
                    .background(Circle().fill(Color.black))
                    .offset(x: 3, y: -1)
                    .opacity(showsBadge ? 1 : 0)
                    .scaleEffect(showsBadge ? 1 : 0.82)
            }
            .frame(width: 44, height: 44)
            .shadow(color: .yellow.opacity(0.3), radius: 10)
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.22), value: showsBadge)
    }
}
