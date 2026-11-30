import AppKit
import Foundation
import KeyVoxPromotions
import SwiftUI

struct MacPromotionCard: View {
    /// The close button's size and its distance from the card's top and trailing edges, as on sheets.
    private static let closeButtonSize: CGFloat = 36
    private static let closeButtonInset: CGFloat = 7
    /// How a closed card leaves: it sinks toward its bottom edge and fades out, then the carousel
    /// settles without it. It stays within its own space, which the carousel clips.
    private static let closingScale: CGFloat = 0.94
    private static let closingDuration = 0.25
    private static let settleAnimation = Animation.easeInOut(duration: 0.35)

    let campaign: PromotionCampaign
    /// Called when the campaign's button is used.
    var onAction: () -> Void = {}
    /// Called when the card's close button is used; returns whether the campaign is still listed
    /// afterwards, as debug options can keep it.
    var onDismiss: () -> Bool = { false }
    /// Whether the card is leaving after its close button was used.
    @State private var isClosing = false

    /// The campaign wording in the language the app is showing.
    private var copy: PromotionCopy {
        campaign.copy(forLanguage: Bundle.main.preferredLocalizations.first)
    }

    /// The campaign wording in the language the app is showing.
    private var copy: PromotionCopy {
        campaign.copy(forLanguage: Bundle.main.preferredLocalizations.first)
    }

    var body: some View {
        SettingsCard(
            fillColor: MacAppTheme.promoCardFill,
            strokeColor: MacAppTheme.promoCardStroke
        ) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 12) {
                    iconView

                    Text(copy.title)
                        .font(.appFont(16))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        // Ends before the close button.
                        .padding(
                            .trailing,
                            campaign.dismissible
                                ? Self.closeButtonSize + Self.closeButtonInset - SettingsCardMetrics.contentPadding
                                : 0
                        )

                    if let sharing = campaign.sharing {
                        shareButton(for: sharing)
                    }
                }

                HStack(alignment: .center, spacing: 16) {
                    Text(copy.message)
                        .font(.appFont(13, variant: .light))
                        .foregroundColor(.primary)
                        .lineSpacing(2)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if let buttonTitle = copy.buttonTitle,
                       let action = campaign.action {
                        AppActionButton(
                            title: buttonTitle,
                            style: .primary,
                            minWidth: 96
                        ) {
                            // The Mac opens no screens from promotions, so only web campaigns reach it.
                            onAction()
                            if case .web(let url) = action {
                                NSWorkspace.shared.open(url)
                            }
                        }
                    }
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            if campaign.dismissible {
                closeButton
            }
        }
        .scaleEffect(isClosing ? Self.closingScale : 1, anchor: .bottom)
        .opacity(isClosing ? 0 : 1)
        .animation(.easeInOut(duration: 0.2), value: campaign.id)
    }

    /// Eases the card down and out, then closes it so the carousel settles without it.
    private func close() {
        guard !isClosing else { return }
        withAnimation(.easeOut(duration: Self.closingDuration)) {
            isClosing = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.closingDuration) {
            let isStillListed = withAnimation(Self.settleAnimation) {
                onDismiss()
            }
            // A campaign that stays listed fades back in.
            if isStillListed {
                withAnimation(.easeOut(duration: Self.closingDuration)) {
                    isClosing = false
                }
            }
        }
    }

    private var closeButton: some View {
        Button(action: close) {
            Image(systemName: "xmark")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white.opacity(0.58))
                .frame(width: Self.closeButtonSize, height: Self.closeButtonSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "Close", comment: "VoiceOver label for the button that closes a promotion card in Settings for good."))
        .padding(.top, Self.closeButtonInset)
        .padding(.trailing, Self.closeButtonInset)
    }

    @ViewBuilder
    private var iconView: some View {
        ZStack {
            ZStack {
                Circle()
                    .fill(MacAppTheme.screenBackground)
                Circle()
                    .fill(MacAppTheme.cardFill)
                Circle()
                    .fill(MacAppTheme.iconFill)
            }
            .frame(width: 44, height: 44)

            switch campaign.icon.kind {
            case .systemImage:
                Image(systemName: campaign.icon.name ?? "sparkles")
                    .font(.appFont(20))
                    .foregroundColor(.yellow)
            case .appBundleIcon:
                Image("logo-white")
                    .resizable()
                    .renderingMode(.template)
                    .foregroundStyle(.white)
                    .scaledToFit()
                    .frame(width: 24, height: 24)
            case .asset:
                Image(campaign.icon.name ?? "")
                    .resizable()
                    .renderingMode(.template)
                    .foregroundStyle(.yellow)
                    .scaledToFit()
                    .frame(width: 24, height: 24)
            }
        }
        .accessibilityHidden(true)
    }

    private func shareButton(for sharing: PromotionSharing) -> some View {
        ShareLink(
            item: sharing.url,
            subject: Text(copy.sharingTitle ?? copy.title),
            message: Text(copy.message)
        ) {
            Image(systemName: "square.and.arrow.up")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "Share \(copy.title)", comment: "VoiceOver label for the share button on a promotion card in Settings. %@ is the promotion's title."))
    }
}
