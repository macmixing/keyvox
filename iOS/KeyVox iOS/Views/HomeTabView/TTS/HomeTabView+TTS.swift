import Foundation
import SwiftUI

extension HomeTabView {
    /// The share button's tap area reaches into both of these spaces: up to the controls above
    /// its row and down to the playback row below it.
    private enum TTSCardLayout {
        /// The space between the card's sections.
        static let sectionSpacing: CGFloat = 12
        /// The space between the title's row and the voice's row.
        static let headerRowSpacing: CGFloat = 4
    }

    private var speakClipboardTitleFirstLineCenterOffset: CGFloat {
        let fontSize: CGFloat = 17
        let font: UIFont

        if let name = AppTypography.resolvedFontName(for: fontSize, variant: .medium),
           let resolvedFont = UIFont(name: name, size: fontSize) {
            font = resolvedFont
        } else {
            font = .systemFont(ofSize: fontSize, weight: .medium)
        }

        return font.ascender - (font.lineHeight / 2)
    }

    @ViewBuilder
    var speakClipboardSection: some View {
        AppCard {
            VStack(alignment: .leading, spacing: TTSCardLayout.sectionSpacing) {
                VStack(alignment: .leading, spacing: TTSCardLayout.headerRowSpacing) {
                    TTSCardHeaderLayout(spacing: 12) {
                        HStack(alignment: .speakClipboardTitleFirstLineCenter, spacing: 4) {
                            Text("Speak Copied Text", comment: "Title of the Home tab card that reads copied text aloud with KeyVox Speak.")
                                .font(.appFont(17))
                                .foregroundStyle(.white)
                                .alignmentGuide(.speakClipboardTitleFirstLineCenter) { dimensions in
                                    dimensions[.firstTextBaseline] - speakClipboardTitleFirstLineCenterOffset
                                }

                            Button(action: handleKeyVoxSpeakHelpAction) {
                                Image(systemName: "questionmark.circle")
                                    .font(.system(size: 16, weight: .regular))
                                    .foregroundStyle(.yellow)
                                    .frame(width: 16, height: 16)
                                    .contentShape(Rectangle())
                                    .padding(8)
                            }
                            .buttonStyle(.plain)
                            .frame(width: 32, height: 32)
                            .accessibilityLabel(String(localized: "Learn about KeyVox Speak", comment: "VoiceOver label for the help button next to the Speak Copied Text title. KeyVox Speak is a brand name and stays in English."))
                            .alignmentGuide(.speakClipboardTitleFirstLineCenter) { dimensions in
                                dimensions[VerticalAlignment.center]
                            }
                        }

                        HStack(alignment: .center, spacing: 8) {
                            if showsTTSTranscriptToggle {
                                ttsTranscriptToggleButton
                                    .padding(.trailing, 8)
                            }

                            if ttsManager.isActive {
                                Button(action: handlePrimaryTTSAction) {
                                    ZStack {
                                        Circle()
                                            .fill(Color.yellow)

                                        if showsPrimaryTTSLoadingSpinner {
                                            NativeActivityIndicator(
                                                color: .black,
                                                style: .medium
                                            )
                                                .frame(width: 18, height: 18)
                                                .transition(.opacity)
                                        } else {
                                            Image(systemName: "stop.fill")
                                                .font(.system(size: 18, weight: .medium))
                                                .foregroundStyle(.black)
                                                .transition(.opacity)
                                        }
                                    }
                                    .frame(width: TTSTransportButton.diameter, height: TTSTransportButton.diameter)
                                    .shadow(color: .yellow.opacity(0.3), radius: 10)
                                }
                                .buttonStyle(.plain)
                                .transition(.scale.combined(with: .opacity))

                                if showsTTSTransportButton {
                                    ttsTransportButton
                                }
                            } else {
                                if showsTTSTransportButton {
                                    ttsTransportButton
                                }

                                AppActionButton(
                                    title: ttsButtonTitle,
                                    style: .primary,
                                    size: .compact,
                                    fontSize: 15,
                                    isEnabled: isTTSButtonEnabled,
                                    action: handlePrimaryTTSAction
                                )
                                .transition(.scale.combined(with: .opacity))
                            }
                        }
                    }

                    HStack(alignment: .center, spacing: 6) {
                        Group {
                            if let systemIconName = ttsVoiceReadinessSystemIconName {
                                Image(systemName: systemIconName)
                                    .font(.system(size: 11, weight: .medium))
                            } else {
                                Image("speak-voice")
                                    .resizable()
                                    .renderingMode(.template)
                                    .scaledToFit()
                                    .frame(width: 12, height: 12)
                            }
                        }
                        .foregroundStyle(ttsVoiceReadinessColor)

                        ttsVoiceShortcutLabel
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(alignment: .trailing) {
                        ShareSheetPresenter(fileURL: $ttsAudioShareController.sharedFileURL)
                            .frame(width: TTSShareAudioButton.tapWidth)
                    }
                    .overlay(alignment: .trailing) {
                        if showsTTSShareButton {
                            TTSShareAudioButton(
                                isPreparing: ttsAudioShareController.isPreparing,
                                topTapOutset: TTSCardLayout.headerRowSpacing,
                                bottomTapOutset: TTSCardLayout.sectionSpacing,
                                action: handleShareTTSAudioAction
                            )
                            .transition(.opacity)
                        }
                    }
                    .animation(.easeInOut(duration: 0.2), value: showsTTSShareButton)
                }

                VStack(alignment: .leading, spacing: 4) {
                    ttsPlaybackRow()

                    if showsTTSCellularDownloadWarning {
                        InlineWarningRow(text: ttsCellularDownloadWarningText)
                    }
                }

                if let activeTTSInstallState {
                    switch activeTTSInstallState {
                    case .downloading(let progress), .installing(let progress):
                        ModelDownloadProgress(progress: progress, showLabel: false)
                    case .notInstalled, .ready, .failed:
                        EmptyView()
                    }
                }

                ttsPreparationProgressSlot
                    .geometryGroup()
                    .animation(.easeOut(duration: 0.14), value: isTTSPreparationVisible)

                if showsExpandedTTSTranscript {
                    ttsTranscriptPanel
                        .transition(.asymmetric(insertion: .scale(scale: 0.96, anchor: .top), removal: .identity))
                }

                if let ttsErrorText {
                    Text(ttsErrorText)
                        .font(.appFont(12))
                        .foregroundStyle(.red)
                }
            }
        }
        .onAppear {
            syncTTSPreparationPresentation()
        }
        .onChange(of: showsTTSPreparationProgress, initial: true) { _, _ in
            updateTTSPreparationPresentation()
        }
        .onDisappear {
            ttsPreparationCollapseTask?.cancel()
        }
        .fullScreenCover(isPresented: $isTTSReaderPresented) {
            ttsReader
                .reportsCoverage(to: $appTabRouter.isHomeCovered)
        }
        .blocksAppReviewRequest(isTTSReaderPresented)
        .onChange(of: currentPlaybackTranscriptText.isEmpty) { _, isEmpty in
            guard isEmpty else { return }
            isTTSReaderPresented = false
        }
    }
}

private extension VerticalAlignment {
    private enum SpeakClipboardTitleFirstLineCenter: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat {
            context[VerticalAlignment.center]
        }
    }

    static let speakClipboardTitleFirstLineCenter = VerticalAlignment(SpeakClipboardTitleFirstLineCenter.self)
}
