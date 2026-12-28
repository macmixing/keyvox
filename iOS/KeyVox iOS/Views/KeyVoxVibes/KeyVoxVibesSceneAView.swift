import KeyVoxStyleRewrite
import SwiftUI

struct KeyVoxVibesSceneAView: View {
    let isVisible: Bool
    let dictationModel: StyleRewriteDictationModel

    @State private var logoOpacity: Double = 0
    @State private var logoScale: CGFloat = 0.7
    @State private var titleOpacity: Double = 0
    @State private var subtitleOpacity: Double = 0
    @State private var rowRevealProgress: Int = 0
    @State private var closingLineOpacity: Double = 0
    @State private var animationTask: Task<Void, Never>?
    @State private var hasAnimated = false

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    Spacer(minLength: 24)

                    LogoBarView(size: 74)
                        .opacity(logoOpacity)
                        .scaleEffect(logoScale)
                        .padding(.bottom, 10)

                    Text("Try KeyVox Vibes", comment: "Title of the first KeyVox Vibes intro page. KeyVox Vibes is a brand name and stays in English.")
                        .font(.appFont(35, variant: .medium))
                        .keyVoxVibesPageTitleTextSize()
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .opacity(titleOpacity)

                    Text("On-device, reversible writing styles.", comment: "Tagline on the first KeyVox Vibes intro page.")
                        .font(.appFont(17, variant: .light))
                        .foregroundStyle(.white.opacity(0.78))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .opacity(subtitleOpacity)
                        .padding(.bottom, 10)

                    VStack(spacing: 4) {
                        ForEach(Array(StyleRewriteStyle.allCases.enumerated()), id: \.element.id) { index, style in
                            exampleRow(style)
                                .opacity(index < rowRevealProgress ? 1 : 0)
                                .offset(y: index < rowRevealProgress ? 0 : 10)
                        }
                    }
                    .padding(.bottom, 10)

                    Text("Totally free.", comment: "Closing line on the first KeyVox Vibes intro page, under the writing style examples. Free of charge.")
                        .font(.appFont(15, variant: .light))
                        .foregroundStyle(.yellow.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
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
            guard visible else {
                stopEntrance()
                finishEntrance()
                return
            }
            startEntranceIfNeeded()
        }
    }

    private func exampleRow(_ style: StyleRewriteStyle) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(style.displayName)
                .font(.appFont(17, variant: .medium))
                .foregroundStyle(.yellow.opacity(0.7))

            Text(style.exampleText(for: dictationModel))
                .font(.appFont(15, variant: .light))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, 17)
        .padding(.top, -3)
        .background(alignment: .leading) {
            RoundedRectangle(cornerRadius: 2)
                .fill(Color.indigo.opacity(0.7))
                .frame(width: 3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.trailing, 10)
        .padding(.vertical, 7)
    }

    private func startEntranceIfNeeded() {
        guard !hasAnimated else { return }
        hasAnimated = true

        stopEntrance()
        logoOpacity = 0
        logoScale = 0.7
        titleOpacity = 0
        subtitleOpacity = 0
        rowRevealProgress = 0
        closingLineOpacity = 0

        animationTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.2))
            guard !Task.isCancelled else { return }

            withAnimation(.spring(response: 0.55, dampingFraction: 0.78)) {
                logoOpacity = 1
                logoScale = 1.0
            }

            try? await Task.sleep(for: .seconds(0.35))
            guard !Task.isCancelled else { return }

            withAnimation(.easeOut(duration: 0.4)) {
                titleOpacity = 1
            }

            try? await Task.sleep(for: .seconds(0.15))
            guard !Task.isCancelled else { return }

            withAnimation(.easeOut(duration: 0.4)) {
                subtitleOpacity = 1
            }

            for index in StyleRewriteStyle.allCases.indices {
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

    private func stopEntrance() {
        animationTask?.cancel()
        animationTask = nil
    }

    private func finishEntrance() {
        guard hasAnimated else { return }
        logoOpacity = 1
        logoScale = 1.0
        titleOpacity = 1
        subtitleOpacity = 1
        rowRevealProgress = StyleRewriteStyle.allCases.count
        closingLineOpacity = 1
    }
}
