import Foundation
import SwiftUI

struct LastTranscriptionCardView: View {
    let text: String?
    let isLoading: Bool

    private enum Layout {
        static let contentPadding: CGFloat = 16
    }

    private var transcriptionText: String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else {
            return nil
        }
        return text
    }

    var body: some View {
        AppCard {
            VStack(alignment: .leading, spacing: 14) {
                Text(
                    isLoading
                        ? String(localized: "Processing...", comment: "Title of the Home tab transcription card while a recording is still being processed.")
                        : String(localized: "Latest Transcription", comment: "Title of the Home tab card that shows the most recent transcription.")
                )
                    .font(.appFont(17))
                    .foregroundStyle(.white)

                Group {
                    if isLoading {
                        HStack {
                            Spacer(minLength: 0)
                            ProgressView()
                                .progressViewStyle(.circular)
                                .tint(.white)
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: .infinity, minHeight: 70)
                        .padding(Layout.contentPadding)
                        .appTranscriptSurface()
                    } else if let transcriptionText {
                        AppTranscriptBox(text: transcriptionText)
                            .id(transcriptionText)
                    } else {
                        HStack(alignment: .center, spacing: 10) {
                            Image(systemName: "waveform.and.mic")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(.yellow)

                            Text("Your last transcription will appear here after you dictate on this device.", comment: "Empty state in the Home tab transcription card before anything has been dictated.")
                                .font(.appFont(14))
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .multilineTextAlignment(.leading)
                        }
                        .padding(Layout.contentPadding)
                        .appTranscriptSurface()
                    }
                }
            }
        }
    }
}
