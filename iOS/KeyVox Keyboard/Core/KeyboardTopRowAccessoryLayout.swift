import UIKit

extension KeyboardLayoutGeometry {
    final class TopRowAccessoryLayout {
        private weak var cancelButton: UIView?
        private weak var settingsButton: UIView?
        private weak var capsLockButton: UIView?
        private weak var speakButton: UIView?
        private weak var paragraphButton: UIView?
        private weak var listsButton: UIView?
        private weak var dictionaryButton: UIView?
        private weak var autoCapitalizationButton: UIView?
        private weak var autoCorrectionButton: UIView?
        private weak var clipsButton: UIView?
        private weak var vibesButton: UIView?
        private weak var logoBarView: UIView?
        private weak var keyGridView: KeyboardKeyGridView?
        private let cancelButtonLeadingConstraint: NSLayoutConstraint
        private let settingsButtonLeadingConstraint: NSLayoutConstraint
        private let capsLockButtonTrailingConstraint: NSLayoutConstraint
        private let cancelButtonCenterYConstraint: NSLayoutConstraint
        private let settingsButtonCenterYConstraint: NSLayoutConstraint
        private let capsLockButtonCenterYConstraint: NSLayoutConstraint
        private let cancelButtonWidthConstraint: NSLayoutConstraint
        private let cancelButtonHeightConstraint: NSLayoutConstraint
        private let settingsButtonWidthConstraint: NSLayoutConstraint
        private let settingsButtonHeightConstraint: NSLayoutConstraint
        private let capsLockButtonWidthConstraint: NSLayoutConstraint
        private let capsLockButtonHeightConstraint: NSLayoutConstraint

        private var settingsButtonLandscapeCenterXConstraint: NSLayoutConstraint?
        private var settingsButtonLandscapeBottomConstraint: NSLayoutConstraint?
        private var settingsButtonLandscapeWidthConstraint: NSLayoutConstraint?
        private var settingsButtonLandscapeHeightConstraint: NSLayoutConstraint?
        private var cancelButtonLandscapeCenterXConstraint: NSLayoutConstraint?
        private var cancelButtonLandscapeBottomConstraint: NSLayoutConstraint?
        private var cancelButtonLandscapeWidthConstraint: NSLayoutConstraint?
        private var cancelButtonLandscapeHeightConstraint: NSLayoutConstraint?
        private weak var cancelLandscapeReferenceView: UIView?
        private var cancelUsesLandscapePosition = false
        private var singleKeyAccessoryStates: [KeyboardToolbarButton: SingleKeyAccessoryConstraintState] = [:]
        private enum VibesAlignment { case bothEdges, leading, trailing }
        private var vibesAlignment = VibesAlignment.bothEdges
        private var vibesButtonHorizontalConstraints: [NSLayoutConstraint] = []
        private var vibesButtonVerticalConstraint: NSLayoutConstraint?
        private var vibesButtonHeightConstraint: NSLayoutConstraint?
        private weak var vibesLeadingReferenceView: UIView?
        private weak var vibesTrailingReferenceView: UIView?
        private var vibesButtonUsesLandscapeHeight = false
        private var vibesButtonUsesCapsLockHeight = false
        private var vibesButtonPortraitHeight: CGFloat = 0
        private var logoBarCenterXConstraint: NSLayoutConstraint?
        private var logoBarVerticalConstraint: NSLayoutConstraint?
        private var logoBarWidthConstraint: NSLayoutConstraint?
        private var logoBarHeightConstraints: [NSLayoutConstraint] = []
        private weak var logoLeadingReferenceView: UIView?
        private var logoBarUsesLandscapeVerticalPosition = false
        private var logoBarUsesCapsLockVerticalPosition = false
        private var logoBarMicrophoneStyle: KeyboardToolbarMicrophoneStyle?

        private struct SingleKeyAccessory {
            let id: KeyboardToolbarButton
            weak var button: UIView?
        }

        private final class SingleKeyAccessoryConstraintState {
            var centerXConstraint: NSLayoutConstraint?
            var verticalConstraint: NSLayoutConstraint?
            var widthConstraint: NSLayoutConstraint?
            var heightConstraints: [NSLayoutConstraint] = []
            weak var referenceView: UIView?
            var usesLandscapeHeight = false
            var usesCapsLockHeight = false

            func deactivateConstraints() {
                NSLayoutConstraint.deactivate([
                    centerXConstraint,
                    verticalConstraint,
                    widthConstraint,
                ].compactMap { $0 } + heightConstraints)
            }
        }

        init(
            cancelButton: UIView,
            settingsButton: UIView,
            capsLockButton: UIView,
            speakButton: UIView,
            paragraphButton: UIView,
            listsButton: UIView,
            dictionaryButton: UIView,
            autoCapitalizationButton: UIView,
            autoCorrectionButton: UIView,
            clipsButton: UIView,
            vibesButton: UIView,
            logoBarView: UIView,
            keyGridView: KeyboardKeyGridView,
            cancelButtonLeadingConstraint: NSLayoutConstraint,
            settingsButtonLeadingConstraint: NSLayoutConstraint,
            capsLockButtonTrailingConstraint: NSLayoutConstraint,
            cancelButtonCenterYConstraint: NSLayoutConstraint,
            settingsButtonCenterYConstraint: NSLayoutConstraint,
            capsLockButtonCenterYConstraint: NSLayoutConstraint,
            cancelButtonWidthConstraint: NSLayoutConstraint,
            cancelButtonHeightConstraint: NSLayoutConstraint,
            settingsButtonWidthConstraint: NSLayoutConstraint,
            settingsButtonHeightConstraint: NSLayoutConstraint,
            capsLockButtonWidthConstraint: NSLayoutConstraint,
            capsLockButtonHeightConstraint: NSLayoutConstraint
        ) {
            self.cancelButton = cancelButton
            self.settingsButton = settingsButton
            self.capsLockButton = capsLockButton
            self.speakButton = speakButton
            self.paragraphButton = paragraphButton
            self.listsButton = listsButton
            self.dictionaryButton = dictionaryButton
            self.autoCapitalizationButton = autoCapitalizationButton
            self.autoCorrectionButton = autoCorrectionButton
            self.clipsButton = clipsButton
            self.vibesButton = vibesButton
            self.logoBarView = logoBarView
            self.keyGridView = keyGridView
            self.cancelButtonLeadingConstraint = cancelButtonLeadingConstraint
            self.settingsButtonLeadingConstraint = settingsButtonLeadingConstraint
            self.capsLockButtonTrailingConstraint = capsLockButtonTrailingConstraint
            self.cancelButtonCenterYConstraint = cancelButtonCenterYConstraint
            self.settingsButtonCenterYConstraint = settingsButtonCenterYConstraint
            self.capsLockButtonCenterYConstraint = capsLockButtonCenterYConstraint
            self.cancelButtonWidthConstraint = cancelButtonWidthConstraint
            self.cancelButtonHeightConstraint = cancelButtonHeightConstraint
            self.settingsButtonWidthConstraint = settingsButtonWidthConstraint
            self.settingsButtonHeightConstraint = settingsButtonHeightConstraint
            self.capsLockButtonWidthConstraint = capsLockButtonWidthConstraint
            self.capsLockButtonHeightConstraint = capsLockButtonHeightConstraint
            singleKeyAccessoryStates = Dictionary(
                uniqueKeysWithValues: singleKeyAccessories.map { ($0.id, SingleKeyAccessoryConstraintState()) }
            )
        }

        /// Positions the buttons from their slots in `slotPlan`.
        func update(
            isLandscape: Bool,
            displayZoom: KeyboardDisplayZoom,
            slotPlan: KeyboardToolbarSlotPlan
        ) {
            guard let keyGridView else { return }

            updateSingleKeyAccessories(isLandscape: isLandscape, slotPlan: slotPlan, keyGridView: keyGridView)
            updateVibesButton(isLandscape: isLandscape, slotPlan: slotPlan, keyGridView: keyGridView)
            updateLogoBar(isLandscape: isLandscape, displayZoom: displayZoom, slotPlan: slotPlan, keyGridView: keyGridView)
            updateCancelButton(isLandscape: isLandscape, slotPlan: slotPlan, keyGridView: keyGridView)
        }

        private func updateSingleKeyAccessories(
            isLandscape: Bool,
            slotPlan: KeyboardToolbarSlotPlan,
            keyGridView: KeyboardKeyGridView
        ) {
            for accessory in singleKeyAccessories {
                guard let state = singleKeyAccessoryStates[accessory.id] else { continue }
                // A button off the toolbar is hidden, and waits over the Settings slot so that Caps
                // Lock, which the other buttons level with, always has a place.
                let slot = slotPlan.singleKeySlots[accessory.id] ?? slotPlan.settingsSlot

                updateSingleKeyAccessory(
                    accessory.button,
                    state: state,
                    slot: slot,
                    isLandscape: isLandscape,
                    canUseCapsLockHeight: accessory.id != .capsLock,
                    keyGridView: keyGridView
                )
            }
        }

        private func updateSingleKeyAccessory(
            _ button: UIView?,
            state: SingleKeyAccessoryConstraintState,
            slot: KeyboardTopRowAccessorySlot,
            isLandscape: Bool,
            canUseCapsLockHeight: Bool,
            keyGridView: KeyboardKeyGridView
        ) {
            guard let button,
                  let currentReferenceView = keyGridView.topRowKeyView(for: slot) else {
                return
            }

            let usesCapsLockHeight = canUseCapsLockHeight && !isLandscape && capsLockButton != nil
            let shouldRefreshConstraints =
                state.referenceView !== currentReferenceView
                || state.usesLandscapeHeight != isLandscape
                || state.usesCapsLockHeight != usesCapsLockHeight

            if shouldRefreshConstraints {
                state.deactivateConstraints()

                state.centerXConstraint = button.centerXAnchor.constraint(equalTo: currentReferenceView.centerXAnchor)
                if isLandscape {
                    state.verticalConstraint = button.bottomAnchor.constraint(
                        equalTo: currentReferenceView.topAnchor,
                        constant: -KeyboardStyle.keyboardRowSpacing
                    )
                } else if canUseCapsLockHeight, let capsLockButton {
                    state.verticalConstraint = button.centerYAnchor.constraint(equalTo: capsLockButton.centerYAnchor)
                } else {
                    state.verticalConstraint = button.bottomAnchor.constraint(
                        equalTo: currentReferenceView.topAnchor,
                        constant: -KeyboardStyle.keyboardRowSpacing
                    )
                }
                state.widthConstraint = button.widthAnchor.constraint(equalTo: currentReferenceView.widthAnchor)
                if isLandscape {
                    state.heightConstraints = [button.heightAnchor.constraint(equalTo: currentReferenceView.heightAnchor)]
                } else if canUseCapsLockHeight, let capsLockButton {
                    state.heightConstraints = [button.heightAnchor.constraint(equalTo: capsLockButton.heightAnchor)]
                } else {
                    state.heightConstraints = portraitHeightConstraints(for: button, referenceView: currentReferenceView)
                }
                state.referenceView = currentReferenceView
                state.usesLandscapeHeight = isLandscape
                state.usesCapsLockHeight = usesCapsLockHeight

                NSLayoutConstraint.activate([
                    state.centerXConstraint!,
                    state.verticalConstraint!,
                    state.widthConstraint!,
                ] + state.heightConstraints)
            }
        }

        // Resolves to min(reference key width, button size) in the layout engine, so the height follows
        // the reference key instead of a width read before the key grid has been laid out.
        private func portraitHeightConstraints(for button: UIView, referenceView: UIView) -> [NSLayoutConstraint] {
            let preferredHeightConstraint = button.heightAnchor.constraint(equalToConstant: KeyboardStyle.buttonSize)
            preferredHeightConstraint.priority = .required - 1
            return [
                button.heightAnchor.constraint(lessThanOrEqualTo: referenceView.widthAnchor),
                button.heightAnchor.constraint(lessThanOrEqualToConstant: KeyboardStyle.buttonSize),
                preferredHeightConstraint,
            ]
        }

        private var singleKeyAccessories: [SingleKeyAccessory] {
            [
                SingleKeyAccessory(id: .speak, button: speakButton),
                SingleKeyAccessory(id: .dictionary, button: dictionaryButton),
                SingleKeyAccessory(id: .paragraphs, button: paragraphButton),
                SingleKeyAccessory(id: .lists, button: listsButton),
                SingleKeyAccessory(id: .capsLock, button: capsLockButton),
                SingleKeyAccessory(id: .autoCapitalization, button: autoCapitalizationButton),
                SingleKeyAccessory(id: .autoCorrection, button: autoCorrectionButton),
                SingleKeyAccessory(id: .clips, button: clipsButton),
            ]
        }

        private func updateVibesButton(
            isLandscape: Bool,
            slotPlan: KeyboardToolbarSlotPlan,
            keyGridView: KeyboardKeyGridView
        ) {
            if slotPlan.vibesLeadingSlot == nil {
                NSLayoutConstraint.deactivate(vibesButtonHorizontalConstraints + [
                    vibesButtonVerticalConstraint,
                    vibesButtonHeightConstraint,
                ].compactMap { $0 })
                vibesButtonHorizontalConstraints = []
                vibesButtonVerticalConstraint = nil
                vibesButtonHeightConstraint = nil
                vibesLeadingReferenceView = nil
                vibesTrailingReferenceView = nil
                return
            }

            guard let vibesButton,
                  let vibesLeadingSlot = slotPlan.vibesLeadingSlot,
                  let vibesTrailingSlot = slotPlan.vibesTrailingSlot,
                  let currentVibesLeadingReferenceView = keyGridView.topRowKeyView(for: vibesLeadingSlot),
                  let currentVibesTrailingReferenceView = keyGridView.topRowKeyView(for: vibesTrailingSlot) else {
                return
            }

            let alignment: VibesAlignment
            if keyGridView.splitState.isSplit,
               vibesLeadingSlot <= .lastBeforeSplit, vibesTrailingSlot > .lastBeforeSplit {
                alignment = slotPlan.microphoneLeadingSlot <= .lastBeforeSplit ? .leading : .trailing
            } else {
                alignment = .bothEdges
            }
            let usesCapsLockHeight = !isLandscape && capsLockButton != nil
            let resolvedVibesButtonPortraitHeight = min(
                currentVibesLeadingReferenceView.bounds.width,
                KeyboardStyle.buttonSize
            )
            let shouldRefreshVibesConstraints =
                vibesLeadingReferenceView !== currentVibesLeadingReferenceView
                || vibesTrailingReferenceView !== currentVibesTrailingReferenceView
                || vibesAlignment != alignment
                || vibesButtonUsesLandscapeHeight != isLandscape
                || vibesButtonUsesCapsLockHeight != usesCapsLockHeight
                || (
                    isLandscape == false
                    && usesCapsLockHeight == false
                    && abs(vibesButtonPortraitHeight - resolvedVibesButtonPortraitHeight) > 0.5
                )

            if shouldRefreshVibesConstraints {
                NSLayoutConstraint.deactivate(vibesButtonHorizontalConstraints + [
                    vibesButtonVerticalConstraint,
                    vibesButtonHeightConstraint,
                ].compactMap { $0 })

                let leading = vibesButton.leadingAnchor.constraint(equalTo: currentVibesLeadingReferenceView.leadingAnchor)
                let trailing = vibesButton.trailingAnchor.constraint(equalTo: currentVibesTrailingReferenceView.trailingAnchor)
                if alignment == .bothEdges {
                    vibesButtonHorizontalConstraints = [leading, trailing]
                } else {
                    // Keep the edge on the mic's half and count only ordinary key gaps in the width.
                    let slotCount = CGFloat(vibesTrailingSlot.rawValue - vibesLeadingSlot.rawValue + 1)
                    vibesButtonHorizontalConstraints = [
                        alignment == .leading ? leading : trailing,
                        vibesButton.widthAnchor.constraint(
                            equalTo: currentVibesLeadingReferenceView.widthAnchor,
                            multiplier: slotCount,
                            constant: KeyboardStyle.keySpacing * (slotCount - 1)
                        ),
                    ]
                }
                vibesAlignment = alignment
                if isLandscape {
                    vibesButtonVerticalConstraint = vibesButton.bottomAnchor.constraint(
                        equalTo: currentVibesLeadingReferenceView.topAnchor,
                        constant: -KeyboardStyle.keyboardRowSpacing
                    )
                } else if let capsLockButton {
                    vibesButtonVerticalConstraint = vibesButton.centerYAnchor.constraint(equalTo: capsLockButton.centerYAnchor)
                } else {
                    vibesButtonVerticalConstraint = vibesButton.bottomAnchor.constraint(
                        equalTo: currentVibesLeadingReferenceView.topAnchor,
                        constant: -KeyboardStyle.keyboardRowSpacing
                    )
                }
                if isLandscape {
                    vibesButtonHeightConstraint = vibesButton.heightAnchor.constraint(equalTo: currentVibesLeadingReferenceView.heightAnchor)
                } else if let capsLockButton {
                    vibesButtonHeightConstraint = vibesButton.heightAnchor.constraint(equalTo: capsLockButton.heightAnchor)
                } else {
                    vibesButtonHeightConstraint = vibesButton.heightAnchor.constraint(equalToConstant: resolvedVibesButtonPortraitHeight)
                }
                vibesLeadingReferenceView = currentVibesLeadingReferenceView
                vibesTrailingReferenceView = currentVibesTrailingReferenceView
                vibesButtonUsesLandscapeHeight = isLandscape
                vibesButtonUsesCapsLockHeight = usesCapsLockHeight
                vibesButtonPortraitHeight = resolvedVibesButtonPortraitHeight

                NSLayoutConstraint.activate(vibesButtonHorizontalConstraints + [
                    vibesButtonVerticalConstraint!,
                    vibesButtonHeightConstraint!,
                ])
            }
        }

        private func updateLogoBar(
            isLandscape: Bool,
            displayZoom: KeyboardDisplayZoom,
            slotPlan: KeyboardToolbarSlotPlan,
            keyGridView: KeyboardKeyGridView
        ) {
            guard let logoBarView,
                  let currentLogoLeadingReferenceView = keyGridView.topRowKeyView(for: slotPlan.microphoneLeadingSlot) else {
                return
            }

            let style = slotPlan.microphoneStyle
            let typedLogoBarView = logoBarView as? KeyboardLogoBarView
            let diameter = (isLandscape
                ? KeyboardLogoBarView.landscapeToolbarDiameter
                : KeyboardLogoBarView.toolbarDiameter) * displayZoom.sizeScale
            let usesCapsLockVerticalPosition = !isLandscape && capsLockButton != nil
            let shouldRefreshLogoConstraints =
                logoLeadingReferenceView !== currentLogoLeadingReferenceView
                || logoBarUsesLandscapeVerticalPosition != isLandscape
                || logoBarUsesCapsLockVerticalPosition != usesCapsLockVerticalPosition
                || logoBarMicrophoneStyle != style

            if shouldRefreshLogoConstraints {
                NSLayoutConstraint.deactivate([
                    logoBarCenterXConstraint,
                    logoBarVerticalConstraint,
                    logoBarWidthConstraint,
                ].compactMap { $0 } + logoBarHeightConstraints)

                logoBarWidthConstraint = nil
                logoBarHeightConstraints = []

                // Change the style after removing the old size constraints so the large circle's
                // fixed size never coexists with one-space constraints, and before activating new
                // one-space constraints so the fixed size is deactivated first.
                typedLogoBarView?.microphoneStyle = style
                if style == .largeCircle {
                    // Shrinks under Display Zoom by the same amount as the keys.
                    typedLogoBarView?.applyToolbarDiameter(diameter)
                }

                if style == .largeCircle {
                    logoBarCenterXConstraint = logoBarView.centerXAnchor.constraint(
                        equalTo: currentLogoLeadingReferenceView.trailingAnchor,
                        constant: KeyboardStyle.keySpacing / 2
                    )
                    if isLandscape {
                        logoBarVerticalConstraint = logoBarView.bottomAnchor.constraint(
                            equalTo: currentLogoLeadingReferenceView.topAnchor,
                            constant: -KeyboardStyle.keyboardRowSpacing
                        )
                    } else if let capsLockButton {
                        // Level with the caps lock button, which keeps its place while hidden;
                        // the Vibes button beside it loses its constraints when hidden.
                        logoBarVerticalConstraint = logoBarView.bottomAnchor.constraint(
                            equalTo: capsLockButton.bottomAnchor
                        )
                    } else {
                        logoBarVerticalConstraint = logoBarView.bottomAnchor.constraint(
                            equalTo: currentLogoLeadingReferenceView.topAnchor,
                            constant: -(KeyboardStyle.keyboardRowSpacing + 10)
                        )
                    }
                } else {
                    logoBarCenterXConstraint = logoBarView.centerXAnchor.constraint(
                        equalTo: currentLogoLeadingReferenceView.centerXAnchor
                    )
                    logoBarWidthConstraint = logoBarView.widthAnchor.constraint(
                        equalTo: currentLogoLeadingReferenceView.widthAnchor
                    )
                    if isLandscape {
                        logoBarVerticalConstraint = logoBarView.bottomAnchor.constraint(
                            equalTo: currentLogoLeadingReferenceView.topAnchor,
                            constant: -KeyboardStyle.keyboardRowSpacing
                        )
                        logoBarHeightConstraints = [
                            logoBarView.heightAnchor.constraint(equalTo: currentLogoLeadingReferenceView.heightAnchor)
                        ]
                    } else if let capsLockButton {
                        logoBarVerticalConstraint = logoBarView.centerYAnchor.constraint(
                            equalTo: capsLockButton.centerYAnchor
                        )
                        logoBarHeightConstraints = [
                            logoBarView.heightAnchor.constraint(equalTo: capsLockButton.heightAnchor)
                        ]
                    } else {
                        logoBarVerticalConstraint = logoBarView.bottomAnchor.constraint(
                            equalTo: currentLogoLeadingReferenceView.topAnchor,
                            constant: -KeyboardStyle.keyboardRowSpacing
                        )
                        logoBarHeightConstraints = portraitHeightConstraints(
                            for: logoBarView,
                            referenceView: currentLogoLeadingReferenceView
                        )
                    }
                }

                logoLeadingReferenceView = currentLogoLeadingReferenceView
                logoBarUsesLandscapeVerticalPosition = isLandscape
                logoBarUsesCapsLockVerticalPosition = usesCapsLockVerticalPosition
                logoBarMicrophoneStyle = style

                NSLayoutConstraint.activate([
                    logoBarCenterXConstraint,
                    logoBarVerticalConstraint,
                    logoBarWidthConstraint,
                ].compactMap { $0 } + logoBarHeightConstraints)
            } else if style == .largeCircle {
                // Shrinks under Display Zoom by the same amount as the keys.
                typedLogoBarView?.applyToolbarDiameter(diameter)
            }
        }

        private func updateCancelButton(
            isLandscape: Bool,
            slotPlan: KeyboardToolbarSlotPlan,
            keyGridView: KeyboardKeyGridView
        ) {
            settingsButtonLeadingConstraint.isActive = false
            settingsButtonCenterYConstraint.isActive = false
            settingsButtonWidthConstraint.isActive = false
            settingsButtonHeightConstraint.isActive = false
            cancelButtonLeadingConstraint.isActive = false
            cancelButtonCenterYConstraint.isActive = false
            cancelButtonWidthConstraint.isActive = false
            cancelButtonHeightConstraint.isActive = false
            capsLockButtonTrailingConstraint.isActive = false
            capsLockButtonCenterYConstraint.isActive = false
            capsLockButtonWidthConstraint.isActive = false
            capsLockButtonHeightConstraint.isActive = false

            guard let cancelReferenceView = keyGridView.topRowKeyView(for: slotPlan.settingsSlot) else {
                NSLayoutConstraint.deactivate([
                    settingsButtonLandscapeCenterXConstraint,
                    settingsButtonLandscapeBottomConstraint,
                    settingsButtonLandscapeWidthConstraint,
                    settingsButtonLandscapeHeightConstraint,
                    cancelButtonLandscapeCenterXConstraint,
                    cancelButtonLandscapeBottomConstraint,
                    cancelButtonLandscapeWidthConstraint,
                    cancelButtonLandscapeHeightConstraint,
                ].compactMap { $0 })

                settingsButtonLandscapeCenterXConstraint = nil
                settingsButtonLandscapeBottomConstraint = nil
                settingsButtonLandscapeWidthConstraint = nil
                settingsButtonLandscapeHeightConstraint = nil
                cancelButtonLandscapeCenterXConstraint = nil
                cancelButtonLandscapeBottomConstraint = nil
                cancelButtonLandscapeWidthConstraint = nil
                cancelButtonLandscapeHeightConstraint = nil
                cancelLandscapeReferenceView = nil
                cancelUsesLandscapePosition = false
                capsLockButtonHeightConstraint.isActive = false
                return
            }

            if cancelLandscapeReferenceView !== cancelReferenceView || cancelUsesLandscapePosition != isLandscape {
                NSLayoutConstraint.deactivate([
                    settingsButtonLandscapeCenterXConstraint,
                    settingsButtonLandscapeBottomConstraint,
                    settingsButtonLandscapeWidthConstraint,
                    settingsButtonLandscapeHeightConstraint,
                    cancelButtonLandscapeCenterXConstraint,
                    cancelButtonLandscapeBottomConstraint,
                    cancelButtonLandscapeWidthConstraint,
                    cancelButtonLandscapeHeightConstraint,
                ].compactMap { $0 })

                if let settingsButton {
                    settingsButtonLandscapeCenterXConstraint = settingsButton.centerXAnchor.constraint(equalTo: cancelReferenceView.centerXAnchor)
                    if isLandscape {
                        settingsButtonLandscapeBottomConstraint = settingsButton.bottomAnchor.constraint(
                            equalTo: cancelReferenceView.topAnchor,
                            constant: -KeyboardStyle.keyboardRowSpacing
                        )
                    } else if let capsLockButton {
                        settingsButtonLandscapeBottomConstraint = settingsButton.centerYAnchor.constraint(equalTo: capsLockButton.centerYAnchor)
                    } else {
                        settingsButtonLandscapeBottomConstraint = settingsButton.bottomAnchor.constraint(
                            equalTo: cancelReferenceView.topAnchor,
                            constant: -KeyboardStyle.keyboardRowSpacing
                        )
                    }
                    settingsButtonLandscapeWidthConstraint = settingsButton.widthAnchor.constraint(equalTo: cancelReferenceView.widthAnchor)
                    if isLandscape {
                        settingsButtonLandscapeHeightConstraint = settingsButton.heightAnchor.constraint(equalTo: cancelReferenceView.heightAnchor)
                    } else if let capsLockButton {
                        settingsButtonLandscapeHeightConstraint = settingsButton.heightAnchor.constraint(equalTo: capsLockButton.heightAnchor)
                    } else {
                        settingsButtonLandscapeHeightConstraint = settingsButton.heightAnchor.constraint(equalToConstant: min(cancelReferenceView.bounds.width, KeyboardStyle.buttonSize))
                    }
                }
                if let cancelButton {
                    cancelButtonLandscapeCenterXConstraint = cancelButton.centerXAnchor.constraint(equalTo: cancelReferenceView.centerXAnchor)
                    if isLandscape {
                        cancelButtonLandscapeBottomConstraint = cancelButton.bottomAnchor.constraint(
                            equalTo: cancelReferenceView.topAnchor,
                            constant: -KeyboardStyle.keyboardRowSpacing
                        )
                    } else if let capsLockButton {
                        cancelButtonLandscapeBottomConstraint = cancelButton.centerYAnchor.constraint(equalTo: capsLockButton.centerYAnchor)
                    } else {
                        cancelButtonLandscapeBottomConstraint = cancelButton.bottomAnchor.constraint(
                            equalTo: cancelReferenceView.topAnchor,
                            constant: -KeyboardStyle.keyboardRowSpacing
                        )
                    }
                    cancelButtonLandscapeWidthConstraint = cancelButton.widthAnchor.constraint(equalTo: cancelReferenceView.widthAnchor)
                    if isLandscape {
                        cancelButtonLandscapeHeightConstraint = cancelButton.heightAnchor.constraint(equalTo: cancelReferenceView.heightAnchor)
                    } else if let capsLockButton {
                        cancelButtonLandscapeHeightConstraint = cancelButton.heightAnchor.constraint(equalTo: capsLockButton.heightAnchor)
                    } else {
                        cancelButtonLandscapeHeightConstraint = cancelButton.heightAnchor.constraint(equalToConstant: min(cancelReferenceView.bounds.width, KeyboardStyle.buttonSize))
                    }
                }
                cancelLandscapeReferenceView = cancelReferenceView
                cancelUsesLandscapePosition = isLandscape

                NSLayoutConstraint.activate([
                    settingsButtonLandscapeCenterXConstraint,
                    settingsButtonLandscapeBottomConstraint,
                    settingsButtonLandscapeWidthConstraint,
                    settingsButtonLandscapeHeightConstraint,
                    cancelButtonLandscapeCenterXConstraint!,
                    cancelButtonLandscapeBottomConstraint!,
                    cancelButtonLandscapeWidthConstraint!,
                    cancelButtonLandscapeHeightConstraint!,
                ].compactMap { $0 })
            }
        }
    }
}
