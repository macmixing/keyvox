import Foundation
import SwiftUI

/// The Speak Anywhere try-it step: copy a passage, press the Action Button, and hear it. The
/// Speak mark's wave moves with the voice while Speak plays and eases back when it stops, and a
/// check appears once the shortcut starts Speak, so it shows the setup worked even with the
/// volume low.
struct SpeakAnywhereTryItView: View {
    private enum Layout {
        static let markSize: CGFloat = 132
        static let successIconSize: CGFloat = 30
    }

    /// Speak only speaks English, so the passage is the same in every language.
    private static let passage = "Hi, I'm KeyVox Speak. Copy any text, press the Action Button, and I'll read it to you, wherever you are."

    let isActive: Bool

    @Environment(\.appHaptics) private var appHaptics
    @EnvironmentObject private var ttsManager: TTSManager
    @EnvironmentObject private var shortcutSpeakCoordinator: ShortcutSpeakCoordinator
    @StateObject private var copyFeedback = CopyFeedbackController()
    @State private var hasPlayedFromShortcut = false
    @State private var successRingScale: CGFloat = 1
    @State private var successRingOpacity: Double = 0
    @State private var markOpacity: Double = 0
    @State private var markScale: CGFloat = 0.7
    @State private var statusOpacity: Double = 0
    @State private var passageOpacity: Double = 0
    @State private var passageOffset: CGFloat = 18
    @State private var animationTask: Task<Void, Never>?
    @State private var hasAnimated = false

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    Spacer(minLength: 20)

                    mark
                        .opacity(markOpacity)
                        .scaleEffect(markScale)
                        .padding(.bottom, 24)

                    status
                        .opacity(statusOpacity)
                        .padding(.bottom, 24)

                    passageCard
                        .opacity(passageOpacity)
                        .offset(y: passageOffset)

                    Spacer(minLength: 48)
                }
                .appReadableWidth()
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
            .scrollIndicators(.hidden)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 24)
        .onChange(of: isActive, initial: true) { _, active in
            guard active else { return }
            startEntranceIfNeeded()
        }
        .onChange(of: shortcutSpeakCoordinator.playedRunCount) { _, _ in
            guard isActive else { return }
            showSuccess()
        }
    }

    /// The voice moves the wave only while this page is the one showing and Speak is audibly
    /// playing, so nothing is measured at any other time.
    private var isVoiceLive: Bool {
        isActive && ttsManager.state == .playing && ttsManager.isPlaybackPaused == false
    }

    private var mark: some View {
        SpeakMarkVoiceView(isVoiceLive: isVoiceLive) {
            CGFloat(ttsManager.currentPlaybackLoudness)
        }
        .frame(width: Layout.markSize, height: Layout.markSize)
        .background {
            Circle()
                .stroke(Color.yellow, lineWidth: 3)
                .scaleEffect(successRingScale)
                .opacity(successRingOpacity)
        }
        .accessibilityHidden(true)
    }

    /// The instruction and the success message share one place, so the page does not move when
    /// one takes over from the other.
    private var status: some View {
        ZStack {
            instruction
                .opacity(hasPlayedFromShortcut ? 0 : 1)
                .accessibilityHidden(hasPlayedFromShortcut)

            success
                .opacity(hasPlayedFromShortcut ? 1 : 0)
                .scaleEffect(hasPlayedFromShortcut ? 1 : 0.92)
                .accessibilityHidden(hasPlayedFromShortcut == false)
        }
        .frame(maxWidth: .infinity)
    }

    private var instruction: some View {
        Text("Copy the text below, then press the Action Button.", comment: "Instruction on the Speak Anywhere try-it page, shown above a short passage and its Copy Text button. Pressing the Action Button runs the Speak Anywhere shortcut, which reads the copied text aloud. Use Apple's official name for the Action Button in this language.")
            .font(.appFont(24, variant: .medium))
            .keyVoxSpeakPageTitleTextSize()
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var success: some View {
        VStack(spacing: 4) {
            // Beside the check while the title fits on one line there; under it otherwise, so a
            // long word never breaks across lines.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    successIcon
                    successTitle
                        .lineLimit(1)
                }

                VStack(spacing: 8) {
                    successIcon
                    successTitle
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Text("Speak Anywhere is ready to go.", comment: "Line under the “You’re all set” title on the Speak Anywhere try-it page, shown once the shortcut has started KeyVox Speak. Speak Anywhere is a brand name and stays in English.")
                .font(.appFont(18, variant: .light))
                .foregroundStyle(.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var successIcon: some View {
        Image(systemName: "checkmark.circle.fill")
            .font(.system(size: Layout.successIconSize, weight: .semibold))
            .foregroundStyle(.yellow)
            .accessibilityHidden(true)
    }

    private var successTitle: some View {
        Text("You’re all set", comment: "Title on the Speak Anywhere try-it page, shown next to a check mark once pressing the Action Button has started KeyVox Speak reading the copied text aloud.")
            .font(.appFont(28, variant: .medium))
            .keyVoxSpeakPageTitleTextSize()
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
    }

    private var passageCard: some View {
        AppCard {
            VStack(spacing: 16) {
                Text(verbatim: Self.passage)
                    .font(.appFont(17, variant: .light))
                    .foregroundStyle(.white.opacity(0.88))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)

                AppActionButton(
                    title: copyFeedback.didCopy
                        ? String(localized: "Copied", comment: "Shown on the Copy Text button of the Speak Anywhere try-it page for a moment after the passage has been copied.")
                        : String(localized: "Copy Text", comment: "Button on the Speak Anywhere try-it page that copies the short passage shown above it, so the Speak Anywhere shortcut can read it aloud."),
                    systemImage: copyFeedback.didCopy ? "checkmark" : "doc.on.doc",
                    systemImageColor: copyFeedback.didCopy ? .black : nil,
                    systemImageWeight: copyFeedback.didCopy ? .black : .regular,
                    style: .primary,
                    minWidth: 84,
                    size: .compact,
                    fontSize: 15
                ) {
                    copyFeedback.copy(Self.passage, appHaptics: appHaptics)
                }
                .animation(.easeInOut(duration: 0.18), value: copyFeedback.didCopy)
            }
        }
    }

    private func showSuccess() {
        appHaptics.success()
        withAnimation(.spring(response: 0.45, dampingFraction: 0.72)) {
            hasPlayedFromShortcut = true
        }

        successRingScale = 0.9
        successRingOpacity = 0.7
        withAnimation(.easeOut(duration: 0.9)) {
            successRingScale = 1.7
            successRingOpacity = 0
        }
    }

    private func startEntranceIfNeeded() {
        guard !hasAnimated else { return }
        hasAnimated = true

        animationTask?.cancel()
        markOpacity = 0
        markScale = 0.7
        statusOpacity = 0
        passageOpacity = 0
        passageOffset = 18

        animationTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.15))
            guard !Task.isCancelled else { return }

            withAnimation(.spring(response: 0.55, dampingFraction: 0.78)) {
                markOpacity = 1
                markScale = 1
            }

            try? await Task.sleep(for: .seconds(0.2))
            guard !Task.isCancelled else { return }

            withAnimation(.easeOut(duration: 0.4)) {
                statusOpacity = 1
            }

            try? await Task.sleep(for: .seconds(0.18))
            guard !Task.isCancelled else { return }

            withAnimation(.spring(response: 0.5, dampingFraction: 0.82)) {
                passageOpacity = 1
                passageOffset = 0
            }
        }
    }
}
