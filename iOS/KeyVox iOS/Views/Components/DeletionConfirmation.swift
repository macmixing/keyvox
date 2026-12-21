import SwiftUI
import UIKit

extension View {
    func deletionConfirmation<Item: DeletionConfirmationItem>(
        _ confirmation: Binding<Item?>,
        onConfirm: @escaping (Item) -> Void
    ) -> some View {
        modifier(
            DeletionConfirmationModifier(
                confirmation: confirmation,
                onConfirm: onConfirm
            )
        )
    }
}

private struct DeletionConfirmationModifier<Item: DeletionConfirmationItem>: ViewModifier {
    @Binding var confirmation: Item?
    let onConfirm: (Item) -> Void
    @AccessibilityFocusState private var isConfirmFocused: Bool

    func body(content: Content) -> some View {
        content
            .accessibilityHidden(confirmation != nil)
            .overlay {
                if let confirmation {
                    ZStack {
                        Color.black.opacity(0.6)
                            .ignoresSafeArea()
                            .contentShape(Rectangle())

                        VStack(alignment: .leading, spacing: 18) {
                            Text(confirmation.title)
                                .font(.appFont(22))
                                .foregroundStyle(.white)

                            Text(confirmation.message)
                                .font(.appFont(15, variant: .light))
                                .foregroundStyle(.white.opacity(0.78))

                            VStack(spacing: 12) {
                                AppActionButton(
                                    title: confirmation.confirmTitle,
                                    style: .destructive,
                                    fillsWidth: true,
                                    size: .regular,
                                    fontSize: 16,
                                    action: {
                                        let activeConfirmation = confirmation
                                        self.confirmation = nil
                                        onConfirm(activeConfirmation)
                                    }
                                )

                                AppActionButton(
                                    title: String(localized: "Cancel", comment: "Button that closes the delete confirmation without deleting anything."),
                                    style: .secondary,
                                    fillsWidth: true,
                                    size: .regular,
                                    fontSize: 16,
                                    action: {
                                        self.confirmation = nil
                                    }
                                )
                                .accessibilityFocused($isConfirmFocused)
                            }
                        }
                        .padding(22)
                        .frame(maxWidth: 420, alignment: .leading)
                        .background(AppTheme.screenBackground)
                        .overlay {
                            RoundedRectangle(cornerRadius: 28, style: .continuous)
                                .stroke(Color.yellow.opacity(0.9), lineWidth: 1.5)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                        .shadow(color: .black.opacity(0.25), radius: 26, y: 12)
                        .padding(.horizontal, 24)
                    }
                    .accessibility(addTraits: .isModal)
                    .transition(.opacity)
                    .zIndex(10)
                    .onAppear {
                        UIApplication.shared.sendAction(
                            #selector(UIResponder.resignFirstResponder),
                            to: nil,
                            from: nil,
                            for: nil
                        )
                        isConfirmFocused = true
                    }
                }
            }
            .animation(.easeInOut(duration: 0.18), value: confirmation != nil)
            .onChange(of: confirmation) { _, newValue in
                if newValue != nil {
                    isConfirmFocused = true
                }
            }
    }
}
