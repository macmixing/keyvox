import KeyVoxPredictiveKeyboard
import UIKit

/// Letter-page typing: shift state, predictions, and autocorrection at word boundaries.
extension KeyboardViewController {
    /// The characters that end a word in the language the keyboard types in, read again when the
    /// language changes.
    private static var wordEndingCharacters: CharacterList? {
        let language = KeyboardTypingLanguage.current
        if latestWordEndingCharacters?.language != language.identifier {
            latestWordEndingCharacters = (language.identifier, try? CharacterList.wordEnding(for: language))
        }
        return latestWordEndingCharacters?.characters
    }

    private static var latestWordEndingCharacters: (language: String, characters: CharacterList?)?

    /// Starts the predictions of the keyboard as it comes on screen. They go once it is off screen:
    /// the system keeps the controller until the next one has appeared, and by then the next one
    /// takes over the engines (`KeyboardSpareEngines`).
    func startPredictionsIfNeeded() {
        guard self.predictionCoordinator == nil else { return }
        let predictionCoordinator = KeyboardPredictionCoordinator(
            memory: KeyboardTypingMemory.current.memory,
            spareEngines: .shared,
            textBeforeCursor: { [weak self] in self?.textDocumentProxy.documentContextBeforeInput },
            selectedText: { [weak self] in self?.textDocumentProxy.selectedText },
            textAfterCursor: { [weak self] in self?.textDocumentProxy.documentContextAfterInput },
            documentIdentifier: { [weak self] in
                self.flatMap { KeyboardDocumentIdentifier.read(from: $0.textDocumentProxy) }
            }
        )
        predictionCoordinator.onBarChange = { [weak self] bar in
            self?.rootContainerView?.suggestionBarView.apply(bar)
        }
        self.predictionCoordinator = predictionCoordinator
        rootContainerView?.keyGridView.reportLetterKeysAgain()
    }

    /// Reads the focused field's traits and starts it on the right page with a fresh
    /// typing session.
    func prepareTypingForCurrentField() {
        dropPendingSwipes()
        typingTraits = KeyboardTypingTraits(proxy: textDocumentProxy, settings: appSettingsStore)
        updateSwipeTyping()
        fieldHasLetters = fieldHoldsLetters()
        isReturnKeyEnabled = fieldAllowsReturn()
        applyOpeningLayout(
            prefersNumberPage: typingTraits.prefersNumberPage,
            opensNumberPad: fieldOpensNumberPad
        )
        predictionCoordinator?.reset()
        if typingTraits.allowsPredictions {
            predictionCoordinator?.prepare()
            applyLearnedVocabulary()
            loadPersonalVocabulary()
            loadEmojiPredictions()
        }
        letterCaseController.reset()
        synchronizeLetterCase()
        updateAccentKey()
        refreshPredictions()
    }

    /// Whether the focused field opens the number pad on the current display.
    var fieldOpensNumberPad: Bool {
        typingTraits.fieldKeys.numberPad != nil && display.showsNumberPad
    }

    /// Opens on the page and key size `KeyboardOpeningLayout` picks.
    func applyOpeningLayout(prefersNumberPage: Bool, opensNumberPad: Bool = false) {
        let layout = KeyboardOpeningLayout.resolve(
            prefersNumberPage: prefersNumberPage,
            opensNumberPad: opensNumberPad,
            isCompactKeysEnabled: appSettingsStore.isCompactKeysEnabled,
            isCompactKeysActive: appSettingsStore.isCompactKeysActive
        )
        keysMode = layout.keysMode
        symbolPage = layout.symbolPage
        holdsOpeningNumberPage = layout.symbolPage != .letters
    }

    /// Call after any change to the text or cursor, including the keyboard's own edits. A
    /// change of the field's traits means the cursor moved to another field while the
    /// keyboard stayed up, which starts that field fresh.
    func handleTypingContextChange() {
        isLastDictationUntouched = dictationChangeController.hasActiveUntouchedInsertion
        guard KeyboardTypingTraits(proxy: textDocumentProxy, settings: appSettingsStore) == typingTraits else {
            prepareTypingForCurrentField()
            updateActiveInsertionVisualState()
            return
        }
        fieldHasLetters = fieldHoldsLetters()
        isReturnKeyEnabled = fieldAllowsReturn()
        predictionCoordinator?.textDidChange()
        synchronizeLetterCase()
        updateAccentKey()
        refreshPredictions()
        updateActiveInsertionVisualState()
    }

    /// Re-reads the field's typing traits after a local typing setting toggles on the toolbar,
    /// updating shift state only when auto-capitalization changed and refreshing predictions
    /// without resetting the active typing page or session.
    func refreshTypingTraitsForSettingChange() {
        guard awaitsFieldState == false else { return }
        let previousAutocapitalization = typingTraits.autocapitalization
        typingTraits = KeyboardTypingTraits(proxy: textDocumentProxy, settings: appSettingsStore)
        if typingTraits.autocapitalization != previousAutocapitalization {
            synchronizeLetterCase()
        }
        refreshPredictions()
    }

    /// Whether the return key takes taps: always, unless the field turns it on only once it holds
    /// text and it holds none.
    private func fieldAllowsReturn() -> Bool {
        textDocumentProxy.enablesReturnKeyAutomatically != true || textDocumentProxy.hasText
    }

    /// Whether the text around the cursor holds any letters; spaces, digits, punctuation, and
    /// emoji alone do not count.
    private func fieldHoldsLetters() -> Bool {
        [
            textDocumentProxy.documentContextBeforeInput,
            textDocumentProxy.selectedText,
            textDocumentProxy.documentContextAfterInput,
        ].contains { text in
            text?.contains(where: \.isLetter) ?? false
        }
    }

    /// Handles letter-page keys before the regular text input path. Returns nil when the
    /// regular path should handle the key.
    func handleTypingActivation(_ activation: KeyboardKeyActivation) -> Bool? {
        switch activation.kind {
        case .shift:
            letterCaseController.handleShift(
                at: activation.timestamp,
                allowsCapsLock: typingTraits.allowsCapsLock
            )
            keypressHaptics.emitKeypressIfEnabled()
            applyLetterCase()
            return true
        case .space:
            return applyWordBoundary(separator: " ", emitsKeypress: true)
        case .returnKey:
            return applyWordBoundary(separator: "\n", emitsKeypress: true)
        case let .character(value) where KeyboardTypingLanguage.current.accentKey?.isMark(value) == true:
            return applyAccentMark(value)
        case let .character(value) where Self.wordEndingCharacters?.contains(value) == true:
            let separator = activation.isHeldKeyChoice
                ? value
                : KeyboardTypingLanguage.current.quotes.text(for: value, after: textDocumentProxy.documentContextBeforeInput)
            return applyWordBoundary(separator: separator, emitsKeypress: false)
        case let .character(value):
            return applyPickedWordSpace(value, typesExactly: activation.isHeldKeyChoice)
                ?? applySwipedWordSpace(activation)
        case .delete where activation.isRepeat == false:
            return deleteSwipedWord()
        default:
            return nil
        }
    }

    /// Deletes whole words for a held delete key, from the emoji search while searching. Returns
    /// false when no word could be deleted.
    func handleDeleteWords(_ count: Int) -> Bool {
        finishPendingSwipe()
        if emojiPanel == .searching {
            return deleteEmojiSearchWords(count)
        }
        dismissRescuedDictation()
        return textInputController.deleteWordsBackward(count) { [weak self] in
            self?.handleTypingContextChange()
        }
    }

    /// A first press of space, return, shift, delete, 123, or the globe that landed close to
    /// a letter key types that letter instead when the letter is the likelier intent.
    func resolveContestedTap(_ activation: KeyboardKeyActivation) -> KeyboardKeyActivation {
        guard let otherKey = contestedOtherKey(for: activation),
              let letter = predictionCoordinator?.intendedLetter(
                  forTapAt: activation.location,
                  onKeyWithFrame: activation.keyFrame,
                  otherKey: otherKey
              ) else {
            return activation
        }
        keypressHaptics.emitKeypressIfEnabled()
        let letterKey = KeyboardKeyModel(kind: .character(String(letter)), widthUnits: 1)
            .applying(letterCaseController.letterCase)
        return KeyboardKeyActivation(
            kind: letterKey.kind,
            location: activation.location,
            keyFrame: activation.keyFrame,
            timestamp: activation.timestamp,
            isRepeat: false,
            isHeldKeyChoice: false
        )
    }

    /// Returns to the letter page for a space that follows a symbol typed on a symbol page.
    /// Compact Keys stay where they are, and so does a number page the keyboard opened on until
    /// the user taps ABC.
    func updateSymbolPage(for kind: KeyboardKeyKind) {
        guard keysMode == .full, holdsOpeningNumberPage == false else { return }
        let page = symbolPageReturnTracker.page(for: kind, on: symbolPage)
        if page != symbolPage {
            symbolPage = page
        }
    }

    /// Records the touch of a typed character that belongs inside a word (`TypingTextRules`), a
    /// letter or an apostrophe such as the accent key types, for prediction, and ends a one-letter
    /// shift after a letter. A letter picked from a held key's popup counts as a tap at the center
    /// of the key held to pick it, so the word's touches keep lining up with its characters.
    func recordTypedCharacter(_ activation: KeyboardKeyActivation) {
        guard case let .character(value) = activation.kind,
              value.count == 1,
              let character = value.first,
              KeyboardTypingLanguage.current.textRules.isWordCharacter(character) else {
            return
        }
        if symbolPage == .letters {
            let location = activation.isHeldKeyChoice && activation.keyFrame.isNull == false
                ? CGPoint(x: activation.keyFrame.midX, y: activation.keyFrame.midY)
                : activation.location
            predictionCoordinator?.recordTap(at: location)
        }
        if character.isLetter {
            letterCaseController.consumeTypedLetter()
        }
    }

    func handleSuggestionSelected(_ item: SuggestionBar.Item) {
        guard let predictionCoordinator else { return }
        finishPendingSwipe()
        interactionHaptics.emitLightIfEnabled()
        textInputController.apply(
            predictionCoordinator.choiceEdit(item, allowsAutocorrection: typingTraits.allowsAutocorrection)
        )
        // An emoji picked from the bar counts toward Frequently Used, as on the system keyboard.
        if item.kind == .emoji {
            emojiFrequentlyUsedStore.recordUse(of: item.text)
        }
        handleTypingContextChange()
    }

    /// Forgets a word the keyboard learned from the user's typing, or the capitals it learned for
    /// a dictionary word, when the user presses and holds it in the suggestion bar, with the
    /// toolbar's thump, and shows the suggestions without it. Holding a word of one of the user's
    /// KeyVox Dictionary entries also forgets that the user turned down the entry's way of
    /// writing it, so it corrects to the entry again; the entries themselves stay. With nothing
    /// to forget, nothing is felt.
    func handleSuggestionLongPressed(_ item: SuggestionBar.Item) {
        let memory = KeyboardTypingMemory.current.memory
        let forgotLearned = memory.forget(item.text)
        let forgotEntryRejection = predictionCoordinator?.userVocabulary.entryForm(of: item.text)
            .map { memory.forgetRejection(of: $0, typed: item.text) } ?? false
        guard forgotLearned || forgotEntryRejection else { return }
        interactionHaptics.emitMediumIfEnabled()
        refreshPredictions()
    }

    /// Brings the user's vocabulary up to date: their KeyVox Dictionary at once, with the
    /// system's names and text replacements as last sent, and again whenever the system sends
    /// them, since it may take long to or never answer. Only what changed since any field before
    /// reaches the suggestions (`KeyboardPredictionEngines`).
    func loadPersonalVocabulary() {
        guard typingTraits.allowsPredictions else { return }
        let dictionaryPhrases = dictionaryCasingStore.dictionaryPhrases()
        updatePersonalVocabulary { $0.dictionaryPhrases = dictionaryPhrases }
        requestSupplementaryLexicon { [weak self] lexicon in
            let entries = KeyboardVocabularySources.entries(of: lexicon)
            DispatchQueue.main.async { [weak self] in
                // The answer can come after the keyboard was released, which no longer suggests.
                guard let self, self.rootContainerView != nil else { return }
                self.updatePersonalVocabulary { $0.lexiconEntries = entries }
            }
        }
    }

    /// Call when what the keyboard learned from the user's typing changes: suggests with it at
    /// once.
    func learnedVocabularyDidChange() {
        applyLearnedVocabulary()
        refreshPredictions()
    }

    /// Hands the suggestions the emoji the bar offers for a word (`barEmoji(for:)`) in the language
    /// the keyboard types in, and shows them once they are read.
    private func loadEmojiPredictions() {
        predictionCoordinator?.emojiForWord = { [weak self] word in
            self?.barEmoji(for: word) ?? []
        }
        KeyboardEmojiPredictionsIndex.shared.load(language: KeyboardTypingLanguage.current.identifier) { [weak self] in
            self?.predictionCoordinator?.refreshEmojiSuggestions()
        }
    }

    /// Hands the suggestions what the keyboard learned from the user's typing.
    func applyLearnedVocabulary() {
        predictionCoordinator?.updateLearnedWords(KeyboardTypingMemory.current.memory.learnedVocabulary)
    }

    private func updatePersonalVocabulary(_ change: (inout KeyboardVocabularySources) -> Void) {
        predictionCoordinator?.updateVocabulary {
            change(&$0)
            $0.typingLanguages = KeyboardTypingLanguage.selection.identifiers
        }
        refreshPredictions()
    }

    /// Starts the check `resolveContestedTap` makes when the finger lands rather than when it
    /// lifts, so the answer is usually ready by then.
    func prepareContestedTap(_ activation: KeyboardKeyActivation) {
        guard let otherKey = contestedOtherKey(for: activation) else { return }
        predictionCoordinator?.prepareIntendedLetter(
            forTapAt: activation.location,
            onKeyWithFrame: activation.keyFrame,
            otherKey: otherKey
        )
    }

    /// What kind of key `activation` presses, when it is a first press of a key whose taps
    /// close to a letter key may be meant for that letter.
    private func contestedOtherKey(for activation: KeyboardKeyActivation) -> ContestedTap.OtherKey? {
        // The emoji search's keys type into the search, which predictions know nothing about.
        guard symbolPage == .letters,
              emojiPanel != .searching,
              typingTraits.allowsPredictions,
              activation.isRepeat == false else {
            return nil
        }
        if case let .character(value) = activation.kind, activation.isHeldKeyChoice == false,
           let accentKey = KeyboardTypingLanguage.current.accentKey,
           value == accentKey.character || accentKey.isMark(value) || value == SmartQuotes.apostrophe {
            // On the letter page only the accent key shows these.
            return .accentKey
        }
        return Self.contestedKey(for: activation.kind)
    }

    private static func contestedKey(for kind: KeyboardKeyKind) -> ContestedTap.OtherKey? {
        switch kind {
        case .space, .returnKey:
            return .wordBoundary
        case .delete:
            return .delete
        case .shift, .numberSymbols, .emoji:
            return .control
        default:
            return nil
        }
    }

    func applyLetterCase() {
        rootContainerView?.keyGridView.setLetterCase(letterCaseController.letterCase)
    }

    /// Matches the letter case to the text; the emoji search keeps its own.
    private func synchronizeLetterCase() {
        guard emojiPanel != .searching else { return }
        letterCaseController.synchronize(
            textBeforeCursor: textDocumentProxy.documentContextBeforeInput,
            autocapitalization: typingTraits.autocapitalization,
            language: KeyboardTypingLanguage.current
        )
        applyLetterCase()
    }

    /// Starts typing in the focused field over in the language the keyboard types in now, keeping
    /// the page showing; call only while the field's document state may be read.
    func restartTypingInCurrentLanguage() {
        // Whether the keys may swipe is the language's too, so the field's traits are read again
        // in it; left as the last language's, the next text change would take them for another
        // field's.
        typingTraits = KeyboardTypingTraits(proxy: textDocumentProxy, settings: appSettingsStore)
        updateSwipeTyping()
        predictionCoordinator?.reset()
        if typingTraits.allowsPredictions {
            predictionCoordinator?.prepare()
            loadEmojiPredictions()
        }
        synchronizeLetterCase()
        updateAccentKey()
        refreshPredictions()
    }

    /// Suggestions are only worked out while they are shown; a word boundary still works out
    /// its autocorrection on the spot when they are hidden.
    private func refreshPredictions() {
        guard typingTraits.showsSuggestions, symbolPage == .letters else {
            predictionCoordinator?.clearBar()
            return
        }
        predictionCoordinator?.refresh(allowsAutocorrection: typingTraits.allowsAutocorrection)
    }

    /// Puts a character that takes the place of the space after a suggestion tap in that space.
    /// Returns nil when the character follows the space, for the regular path to type it.
    private func applyPickedWordSpace(_ character: String, typesExactly: Bool) -> Bool? {
        guard typingTraits.allowsPredictions,
              let edit = predictionCoordinator?.pickedWordSpaceEdit(character: character, typesExactly: typesExactly) else {
            return nil
        }
        textInputController.apply(edit)
        handleTypingContextChange()
        return true
    }

    /// Puts a space between a word just swiped in and a letter tapped right after it, then the
    /// letter, which starts a typed word, as on the system keyboard. Returns nil otherwise, for the
    /// regular path to type the letter.
    private func applySwipedWordSpace(_ activation: KeyboardKeyActivation) -> Bool? {
        guard typingTraits.allowsPredictions,
              case let .character(letter) = activation.kind,
              let edit = predictionCoordinator?.swipedWordLetterEdit(letter: letter) else {
            return nil
        }
        textInputController.apply(edit)
        recordTypedCharacter(activation)
        handleTypingContextChange()
        return true
    }

    /// Applies an autocorrection, if one is due, together with the separator that ended
    /// the word, and the separator that ends a word just swiped in, so the first space after it
    /// is a plain one. Returns nil otherwise so the regular path inserts the separator (keeping
    /// behaviors such as the double-space period).
    private func applyWordBoundary(separator: String, emitsKeypress: Bool) -> Bool? {
        guard typingTraits.allowsPredictions,
              let edit = predictionCoordinator?.appliedWordBoundaryEdit(
                  separator: separator,
                  allowsAutocorrection: typingTraits.allowsAutocorrection
              ) else {
            return nil
        }
        if emitsKeypress {
            keypressHaptics.emitKeypressIfEnabled()
        }
        textInputController.apply(edit)
        handleTypingContextChange()
        return true
    }
}
