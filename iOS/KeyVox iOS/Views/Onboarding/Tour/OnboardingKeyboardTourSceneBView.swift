import SwiftUI
import UIKit

struct OnboardingKeyboardTourSceneBView: View {
    private enum Metrics {
        static let preferredInstructionFontSize: CGFloat = 21
        static let fallbackInstructionFontSize: CGFloat = 17
        static let iPhoneMinimumInstructionGap: CGFloat = 20
        static let iPadMinimumInstructionGap: CGFloat = 5
        static let maximumInstructionGap: CGFloat = 34
    }

    @State private var isInstructionVisible = false
    @State private var instructionRevealTask: Task<Void, Never>?

    private var minimumInstructionGap: CGFloat {
        UIDevice.current.model == "iPad"
            ? Metrics.iPadMinimumInstructionGap
            : Metrics.iPhoneMinimumInstructionGap
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            sceneContent(fontSize: Metrics.preferredInstructionFontSize)
            sceneContent(fontSize: Metrics.fallbackInstructionFontSize)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            startInstructionReveal()
        }
        .onDisappear {
            stopInstructionReveal()
        }
    }

    /// The instruction sits above the logo, and a hidden copy of it sits below, so the logo stays
    /// centered in the scene while the instruction keeps its place above it.
    private func sceneContent(fontSize: CGFloat) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)

            instruction(fontSize: fontSize)
                .opacity(isInstructionVisible ? 1 : 0)

            instructionGap

            OnboardingLogoPopInSequence(size: 90, delay: 0.5)

            instructionGap

            instruction(fontSize: fontSize)
                .hidden()
                .accessibilityHidden(true)

            Spacer(minLength: 0)
        }
    }

    private var instructionGap: some View {
        Spacer(minLength: minimumInstructionGap)
            .frame(maxHeight: Metrics.maximumInstructionGap)
    }

    private func instruction(fontSize: CGFloat) -> some View {
        Text("Tap the microphone & speak.", comment: "Instruction in the onboarding keyboard tour for starting dictation with the keyboard's microphone button.")
            .font(.appFont(fontSize, variant: .light))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: true)
    }

    private func startInstructionReveal() {
        stopInstructionReveal()
        isInstructionVisible = false

        instructionRevealTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.5))
            guard Task.isCancelled == false else { return }

            withAnimation(.easeInOut(duration: 0.35)) {
                isInstructionVisible = true
            }
        }
    }

    private func stopInstructionReveal() {
        instructionRevealTask?.cancel()
        instructionRevealTask = nil
        isInstructionVisible = false
    }

    struct GuidanceView: View {
        var body: some View {
            OnboardingKeyboardTourGuidanceText(
                text: Text("Tap again to transcribe.", comment: "Instruction in the onboarding keyboard tour for stopping dictation so the speech becomes text.")
            )
        }
    }
}
