import Foundation
import KeyVoxPromotions
import SwiftUI

struct IOSPromotionCard: View {
    /// The close button's size and its distance from the card's top and trailing edges, as on sheets.
    private static let closeButtonSize: CGFloat = 36
    private static let closeButtonInset: CGFloat = 7

    let campaign: PromotionCampaign
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var appTabRouter: AppTabRouter
    @EnvironmentObject private var promotionCenter: PromotionCenter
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
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                iconView

                Text(copy.title)
                    .font(.appFont(18))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // Wraps before the close button.
                    .padding(
                        .trailing,
                        campaign.dismissible
                            ? Self.closeButtonSize + Self.closeButtonInset - AppTheme.cardPadding
                            : 0
                    )

                if let sharing = campaign.sharing {
                    shareButton(for: sharing)
                }
            }

            Text(copy.message)
                .font(.appFont(15, variant: .light))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let buttonTitle = copy.buttonTitle,
               let action = campaign.action {
                AppActionButton(
                    title: buttonTitle,
                    style: .primary,
                    fillsWidth: true
                ) {
                    perform(action)
                }
            }
        }
        .padding(AppTheme.cardPadding)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius)
                .fill(Color.yellow.opacity(0.14))
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius)
                        .stroke(Color.yellow.opacity(0.32), lineWidth: 1)
                )
        )
        .overlay(alignment: .topTrailing) {
            if campaign.dismissible {
                closeButton
            }
        }
        .offset(y: isClosing ? IOSPromotionCloseAnimation.drop : 0)
        .opacity(isClosing ? 0 : 1)
        .animation(.easeInOut(duration: 0.2), value: campaign.id)
    }

    private func perform(_ action: PromotionAction) {
        promotionCenter.recordAction(forCampaignID: campaign.id)
        switch action {
        case .web(let url):
            openURL(url)
        case .screen(let name):
            guard let screen = IOSPromotionScreen(rawValue: name) else { return }
            IOSPromotionScreenOpener.open(screen, appTabRouter: appTabRouter)
        }
    }

    private var closeButton: some View {
        Button {
            guard !isClosing else { return }
            // The card eases down and out first; the carousel then settles without it.
            withAnimation(IOSPromotionCloseAnimation.leave) {
                isClosing = true
            } completion: {
                withAnimation(IOSPromotionCloseAnimation.settle) {
                    promotionCenter.dismissCampaign(withID: campaign.id)
                }
                // Debug options can keep a closed campaign listed; it then fades back in.
                if promotionCenter.campaigns.contains(where: { $0.id == campaign.id }) {
                    withAnimation(IOSPromotionCloseAnimation.leave) {
                        isClosing = false
                    }
                }
            }
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white.opacity(0.58))
                .frame(width: Self.closeButtonSize, height: Self.closeButtonSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "Close", comment: "VoiceOver label for the button that closes a promotion card on the Home tab for good."))
        .padding(.top, Self.closeButtonInset)
        .padding(.trailing, Self.closeButtonInset)
    }

    @ViewBuilder
    private var iconView: some View {
        ZStack {
            ZStack {
                Circle()
                    .fill(AppTheme.screenBackground)
                Circle()
                    .fill(AppTheme.cardFill)
                Circle()
                    .fill(AppTheme.accent.opacity(0.4))
            }
            .frame(width: 32, height: 32)

            switch campaign.icon.kind {
            case .systemImage:
                Image(systemName: campaign.icon.name ?? "sparkles")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.yellow)
            case .appBundleIcon:
                Image("keyvox-circle")
                    .resizable()
                    .renderingMode(.template)
                    .foregroundStyle(.white)
                    .scaledToFit()
                    .frame(width: 20, height: 20)
            case .asset:
                Image(campaign.icon.name ?? "")
                    .resizable()
                    .renderingMode(.template)
                    .foregroundStyle(.yellow)
                    .scaledToFit()
                    .frame(width: 16, height: 16)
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
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "Share \(copy.title)", comment: "VoiceOver label for the share button on a promotion card on the Home tab. The placeholder is the promotion's title."))
        .padding(.trailing, -8)
    }
}
