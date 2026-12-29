import SwiftUI

struct KeyVoxVibesUpdateSceneView: View {
    private struct Row: Identifiable {
        let id: Int
        let icon: String
        var title: String?
        let subtitle: String
    }

    private static let improvements: [Row] = [
        Row(id: 0, icon: "bolt.fill", title: String(localized: "2× faster", comment: "Row title on the KeyVox Vibes page telling people who already know Vibes that it got better."), subtitle: String(localized: "Short dictations finish in under a second.", comment: "Row description under “2× faster” on the KeyVox Vibes page telling people who already know Vibes that it got better.")),
        Row(id: 1, icon: "checkmark.bubble.fill", title: String(localized: "2× more messages ready to send", comment: "Row title on the KeyVox Vibes page telling people who already know Vibes that it got better. Twice as many messages need no fixes before they are sent."), subtitle: String(localized: "Better punctuation, grammar, capitalization and smarter corrections when you change your mind mid-sentence.", comment: "Row description under “2× more messages ready to send” on the KeyVox Vibes page telling people who already know Vibes that it got better.")),
    ]

    private static let freeForEveryone = Row(id: 2, icon: "gift.fill", title: String(localized: "Free for everyone", comment: "Row title on the KeyVox Vibes page telling people who already know Vibes that it got better. Free of charge; people who bought Vibes see a thank-you instead."), subtitle: String(localized: "Enjoy Casual, Chill and Polished without purchases or limits.", comment: "Row description under “Free for everyone” on the KeyVox Vibes page. Casual, Chill, and Polished are the names of the Vibes and stay in English."))

    private static let supporterThanks = Row(id: 2, icon: "heart.fill", subtitle: String(localized: "Thank you for supporting KeyVox and helping make these improvements possible.", comment: "Row on the KeyVox Vibes page telling people who already know Vibes that it got better. Shown only to people who bought Vibes, with a heart icon."))

    let isVisible: Bool
    let hasPurchasedVibes: Bool

    @State private var logoOpacity: Double = 0
    @State private var logoScale: CGFloat = 0.7
    @State private var titleOpacity: Double = 0
    @State private var rowRevealProgress: Int = 0
    @State private var closingLineOpacity: Double = 0
    @State private var animationTask: Task<Void, Never>?
    @State private var hasAnimated = false

    private var rows: [Row] {
        Self.improvements + [hasPurchasedVibes ? Self.supporterThanks : Self.freeForEveryone]
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    Spacer(minLength: 24)

                    Image("vibes-circle-fill")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 84, height: 84)
                        .opacity(logoOpacity)
                        .scaleEffect(logoScale)
                        .padding(.bottom, 20)
                        .accessibilityHidden(true)

                    Text("Vibes Is Way Better", comment: "Title of the KeyVox Vibes page telling people who already know Vibes that it got faster and more accurate. Vibes is a brand name, treated as singular, and stays in English. Matches the title “Speak Is Way Faster”.")
                        .font(.appFont(33, variant: .medium))
                        .keyVoxVibesPageTitleTextSize()
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .opacity(titleOpacity)
                        .padding(.bottom, 24)

                    VStack(spacing: 12) {
                        ForEach(rows) { row in
                            KeyVoxVibesRowView(icon: .system(row.icon), title: row.title, subtitle: row.subtitle)
                                .opacity(row.id < rowRevealProgress ? 1 : 0)
                                .offset(y: row.id < rowRevealProgress ? 0 : 10)
                        }
                    }

                    Text("Still entirely on-device. Still completely private.", comment: "Closing line on the KeyVox Vibes page telling people who already know Vibes that it got better.")
                        .font(.appFont(15, variant: .light))
                        .foregroundStyle(.yellow.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 14)
                        .opacity(closingLineOpacity)

                    Spacer(minLength: 48)
                }
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
            .scrollIndicators(.hidden)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 24)
        .onChange(of: isVisible, initial: true) { _, visible in
            guard visible else { return }
            startEntranceIfNeeded()
        }
    }

    private func startEntranceIfNeeded() {
        guard !hasAnimated else { return }
        hasAnimated = true

        animationTask?.cancel()
        animationTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.2))
            guard !Task.isCancelled else { return }

            withAnimation(.spring(response: 0.55, dampingFraction: 0.78)) {
                logoOpacity = 1
                logoScale = 1
            }

            try? await Task.sleep(for: .seconds(0.2))
            guard !Task.isCancelled else { return }

            withAnimation(.easeOut(duration: 0.4)) {
                titleOpacity = 1
            }

            for index in rows.indices {
                try? await Task.sleep(for: .seconds(0.12))
                guard !Task.isCancelled else { return }

                withAnimation(.spring(response: 0.4, dampingFraction: 0.82)) {
                    rowRevealProgress = index + 1
                }
            }

            try? await Task.sleep(for: .seconds(0.14))
            guard !Task.isCancelled else { return }

            withAnimation(.easeOut(duration: 0.3)) {
                closingLineOpacity = 1
            }
        }
    }
}
