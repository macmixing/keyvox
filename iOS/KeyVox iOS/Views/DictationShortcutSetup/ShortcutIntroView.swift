import Foundation
import SwiftUI

struct ShortcutIntroView: View {
    private enum Layout {
        static let videoSize: CGFloat = 160
    }

    private struct FeatureItem: Identifiable {
        enum Icon {
            case system(String)
            case asset(String)
        }

        let id: Int
        let icon: Icon
        let label: String
    }

    private static let controlCenterItem = FeatureItem(id: 0, icon: .system("switch.2"), label: String(localized: "Add to Control Center", comment: "Feature list item on the dictation shortcut intro page. Use Apple's official name for Control Center in this language."))
    private static let actionButtonItem = FeatureItem(id: 1, icon: .system("hand.tap.fill"), label: String(localized: "Map to Action Button", comment: "Feature list item on the dictation shortcut intro page about assigning the shortcut to the Action Button. Use Apple's official name for the Action Button in this language."))
    private static func anyAppItem(for purpose: ShortcutIntroPurpose) -> FeatureItem {
        switch purpose {
        case .dictation:
            FeatureItem(id: 2, icon: .system("mic.fill"), label: String(localized: "Dictate in any app, instantly", comment: "Feature list item on the dictation shortcut intro page."))
        case .speakAnywhere:
            FeatureItem(id: 2, icon: .asset("speak-mark"), label: String(localized: "Hear copied text in any app, instantly", comment: "Feature list item on the Speak Anywhere shortcut intro page: KeyVox Speak reads copied text aloud from any app."))
        }
    }

    /// A device without an Action Button leaves that item out.
    private static func featureItems(for purpose: ShortcutIntroPurpose, hasActionButton: Bool) -> [FeatureItem] {
        hasActionButton
            ? [controlCenterItem, actionButtonItem, anyAppItem(for: purpose)]
            : [controlCenterItem, anyAppItem(for: purpose)]
    }

    private static func subtitle(hasActionButton: Bool) -> LocalizedStringKey {
        hasActionButton
            ? "Use it from Control Center,\nthe Action Button, and more."
            : "Use it from Control Center and more."
    }

    let purpose: ShortcutIntroPurpose
    let videoAsset: DictationShortcutSetupVideoAsset
    let isActive: Bool
    let animatesEntrance: Bool

    @EnvironmentObject private var hingePresence: AppHingePresence
    @State private var titleOpacity: Double
    @State private var titleOffset: CGFloat
    @State private var subtitleOpacity: Double
    @State private var videoOpacity: Double
    @State private var videoOffset: CGFloat
    @State private var featureRevealProgress: Int
    @State private var bottomTextOpacity: Double
    @State private var animationTask: Task<Void, Never>?
    @State private var hasAnimated: Bool

    init(
        purpose: ShortcutIntroPurpose,
        videoAsset: DictationShortcutSetupVideoAsset,
        isActive: Bool,
        animatesEntrance: Bool
    ) {
        self.purpose = purpose
        self.videoAsset = videoAsset
        self.isActive = isActive
        self.animatesEntrance = animatesEntrance

        let showsCompletedState = animatesEntrance == false
        _titleOpacity = State(initialValue: showsCompletedState ? 1 : 0)
        _titleOffset = State(initialValue: showsCompletedState ? 0 : 14)
        _subtitleOpacity = State(initialValue: showsCompletedState ? 1 : 0)
        _videoOpacity = State(initialValue: showsCompletedState ? 1 : 0)
        _videoOffset = State(initialValue: showsCompletedState ? 0 : 18)
        // Every item any device lists, so a completed page starts with all of its items shown.
        _featureRevealProgress = State(
            initialValue: showsCompletedState ? Self.featureItems(for: purpose, hasActionButton: true).count : 0
        )
        _bottomTextOpacity = State(initialValue: showsCompletedState ? 1 : 0)
        _hasAnimated = State(initialValue: showsCompletedState)
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    VStack(spacing: 10) {
                        title
                            .font(.appFont(35, variant: .medium))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .opacity(titleOpacity)
                            .offset(y: titleOffset)

                        Text(Self.subtitle(hasActionButton: hingePresence.hasActionButton))
                            .font(.appFont(17, variant: .light))
                            .foregroundStyle(.white.opacity(0.72))
                            .multilineTextAlignment(.center)
                            .opacity(subtitleOpacity)
                    }
                    .padding(.bottom, 28)

                    DictationShortcutSetupVideoView(
                        asset: shownVideoAsset,
                        isActive: isActive
                    )
                    // The hinge is reported after launch, so the player starts over on the
                    // video that applies once it arrives.
                    .id(shownVideoAsset.name)
                    .frame(width: Layout.videoSize, height: Layout.videoSize)
                    .accessibilityHidden(true)
                    .opacity(videoOpacity)
                    .offset(y: videoOffset)
                    .padding(.bottom, 28)

                    VStack(spacing: 10) {
                        ForEach(Array(featureItems.enumerated()), id: \.element.id) { index, item in
                            featureRow(item)
                                .opacity(index < featureRevealProgress ? 1 : 0)
                                .offset(y: index < featureRevealProgress ? 0 : 12)
                        }
                    }
                    .padding(.bottom, 20)

                    Text("Setup only takes a few quick steps.", comment: "Note at the bottom of the dictation shortcut intro page.")
                        .font(.appFont(15, variant: .light))
                        .foregroundStyle(.white.opacity(0.5))
                        .multilineTextAlignment(.center)
                        .opacity(bottomTextOpacity)

                    Spacer(minLength: 48)
                }
                .appReadableWidth()
                .frame(maxWidth: .infinity, minHeight: geometry.size.height, alignment: .top)
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, AppTheme.screenPadding)
        .onChange(of: isActive, initial: true) { _, active in
            guard active, animatesEntrance else { return }
            startEntranceIfNeeded()
        }
    }

    private var shownVideoAsset: DictationShortcutSetupVideoAsset {
        hingePresence.hasHinge ? DictationShortcutSetupPage.shortcutIntroHingeVideoAsset : videoAsset
    }

    private var featureItems: [FeatureItem] {
        Self.featureItems(for: purpose, hasActionButton: hingePresence.hasActionButton)
    }

    /// Speak Anywhere is a brand name and stays in English.
    private var title: Text {
        switch purpose {
        case .dictation:
            Text("Dictate Anywhere", comment: "Title of the dictation shortcut intro page.")
        case .speakAnywhere:
            Text(verbatim: "Speak Anywhere")
        }
    }

    @ViewBuilder
    private func featureIcon(_ icon: FeatureItem.Icon) -> some View {
        switch icon {
        case .system(let symbol):
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(.yellow)
        case .asset(let assetName):
            Image(assetName)
                .resizable()
                .renderingMode(.template)
                .scaledToFit()
                .frame(width: 18, height: 18)
                .foregroundStyle(.yellow)
        }
    }

    private func featureRow(_ item: FeatureItem) -> some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(AppTheme.accent.opacity(0.4))
                    .frame(width: 34, height: 34)

                featureIcon(item.icon)
            }

            Text(item.label)
                .font(.appFont(16, variant: .light))
                .foregroundStyle(.white.opacity(0.88))

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius)
                .fill(Color.white.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius)
                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                )
        )
    }

    private func startEntranceIfNeeded() {
        guard !hasAnimated else { return }
        hasAnimated = true

        animationTask?.cancel()
        titleOpacity = 0
        titleOffset = 14
        subtitleOpacity = 0
        videoOpacity = 0
        videoOffset = 18
        featureRevealProgress = 0
        bottomTextOpacity = 0

        animationTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.2))
            guard !Task.isCancelled else { return }

            withAnimation(.spring(response: 0.5, dampingFraction: 0.82)) {
                titleOpacity = 1
                titleOffset = 0
            }

            try? await Task.sleep(for: .seconds(0.2))
            guard !Task.isCancelled else { return }

            withAnimation(.easeOut(duration: 0.4)) {
                subtitleOpacity = 1
            }

            try? await Task.sleep(for: .seconds(0.3))
            guard !Task.isCancelled else { return }

            withAnimation(.spring(response: 0.5, dampingFraction: 0.82)) {
                videoOpacity = 1
                videoOffset = 0
            }

            for index in featureItems.indices {
                try? await Task.sleep(for: .seconds(0.14))
                guard !Task.isCancelled else { return }

                withAnimation(.spring(response: 0.42, dampingFraction: 0.8)) {
                    featureRevealProgress = index + 1
                }
            }

            try? await Task.sleep(for: .seconds(0.2))
            guard !Task.isCancelled else { return }

            withAnimation(.easeOut(duration: 0.35)) {
                bottomTextOpacity = 1
            }
        }
    }
}
