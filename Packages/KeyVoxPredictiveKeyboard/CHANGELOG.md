# Changelog

All notable changes to `KeyVoxPredictiveKeyboard` will be documented in this file.

The format loosely follows Keep a Changelog, and the package uses semantic versioning for shared typing prediction and correction behavior within the KeyVox monorepo.

---

## [2.2.0] - 2026-12-25

A host can hand a loaded prediction computer from one keyboard to the next and have it start on the language's default letter keys, as a new one does.

### Includes

- `PredictionComputer.resetKeyboardGeometry()` goes back to the letter layout's default keys, without space bars, until the host reports the next keyboard's own; suggestions, corrections, and swipes are then what a new computer gives.

### Notes

- `2.2.0` adds public API (`PredictionComputer.resetKeyboardGeometry()`); nothing changes for a host that does not call it.

## [2.1.0] - 2026-12-02

A host can forget that the user turned down one correction, so a KeyVox Dictionary entry's own way of writing a word applies again after the user kept it typed another way; a letter tapped beside the space bar in place of the space between two words is corrected to the two words; and a host that does not type can read a letter layout's rows.

### Includes

- `TypingMemory.forgetRejection(of:typed:)` forgets that the user turned down a correction of a typed word, for now or for good, as choosing the correction does, saves the change, and returns whether the user had turned it down.
- `PredictionComputer.updateKeyboardGeometry(_:spaceBars:keyboardSize:)` and `PredictiveEngine.updateKeyboardGeometry(_:spaceBars:keyboardSize:)` take the space bars' frames beside the letter keys'. With them, when the typed letters are no dictionary word and a typed letter's touch lies near a space bar, the native search is run a second time on the letter keys and the space bars, in a search session of its own, and the readings of the typed letters as two words that put the missed space where a letter was tapped beside a space bar are added after the first search's two-word readings; `MissingSpaceCorrector` weighs them as it weighs every two-word reading, so a word whose space was tapped as the letter above the space bar is corrected to its two words instead of to one longer word. The first search, its one-word candidates, and the user's own words' search run on the letter keys alone, as before, and a host that gives no space bars types as before.
- The native result holds up to 32 two-word readings, up from 16, so the readings the space bars add are not cut off behind the first search's.
- `KeyboardLayoutModel.spaceBarFrames` gives the simulated letter page's space bar, which the typing regression check and `Tools/KeyVoxTypingHarness` hand the engine as the keyboard does.
- `LetterKeyLayoutFile`, in the `KeyVoxTypingLanguageCatalog` product, reads one letter layout's file, its name, its rows, and how its shift and delete keys are drawn, from a copy of the package's data inside another bundle (`LetterKeyLayoutFile(identifier:containingBundleURL:)`), opening only that file, so a host that does not type, such as the KeyVox app reading the keyboard extension's copy, can draw the rows of the user's letter layout. `LetterKeyRow` is declared in that product beside it, `LetterKeyLayout.bundled(identifier:)` decodes the same file through it, and `KeyVoxPredictiveKeyboard` re-exports the product, so hosts that import `KeyVoxPredictiveKeyboard` use `LetterKeyRow` as before.

### Notes

- `2.1.0` adds public API (`TypingMemory.forgetRejection(of:typed:)`, the `spaceBars` parameter, empty by default, of `updateKeyboardGeometry`, and `LetterKeyLayoutFile`); `TypingMemory.forget(_:)` is unchanged.

## [2.0.0] - 2026-11-26

Typing languages, Apple's letter layouts, and swipe typing: each language the keyboard types in is read from its own folder, English first and German and Spanish beside it; each of Apple's letter layouts is bundled as data; and a finger sliding across the letter keys types the word it traces.

### Includes

- `TypingLanguage.bundled(identifier:)` reads one language from `PredictiveData/<identifier>`: its dictionary, context model, rankers, accent overlay, word lists, held-key characters, and spacing character lists, and from its `language.json` the letter rows, the letters single-letter edits try, the vowels a short typed word needs, the always-capitalized words, and the quotation marks.
- `PredictiveEngine(language:)` replaces `EnglishPredictiveEngine()`, and the native engine takes the language's edit letters and vowels instead of its own English ones, counting a short typed word's length in letters.
- `PredictiveTypingSession(language:)`, `HeldKeyCharacters.bundled(for:)`, and the `CharacterList` lists take the language; `WordCasing` and `SmartQuotes` are the language's (`TypingLanguage.casing`, `TypingLanguage.quotes`), with `WordCasing.writingAlwaysCapitalized` in place of `capitalizingPronoun`.
- The words spelled only with capitals come from the language's `KeyVoxLinguistics` list (`CapitalizedSpellings(languageCode:)`).
- German (`PredictiveData/de`): its `language.json` shows QWERTZ-German and lists QWERTZ, QWERTY, and AZERTY in Apple's order (iOS 27.2 `SWLayouts`), edits try every letter German types (a to z, ä, ö, ü, ß), and the quote keys type „ “ and ‚ ‘, as Apple's German keyboard was measured typing them; its held keys offer Apple's German accents, the key's own letter first and without the umlauts that have keys of their own, as the phone draws them, and its punctuation popups lay out as the phone's (the apostrophe key: › ‹ ‚ ' ’); and its character lists are the ones Apple's German keyboard was measured with on the iOS 27.2 simulator: ‚ ‹ › end a word as « » do, the apostrophe key carries it on, a picked word keeps its space before an apostrophe, a picked word is spaced away from “ and ‘ as from ”, and „ « » ‚ ‹ › offer no next words; the apostrophe key's popup is ` ‘ › ‹ ‚ ' ’ and the web endings' .eu .de .us .edu .com .net .org.
- `TypingTextRules` (`TypingLanguage.textRules`) reads the text around the cursor as the language writes it: the language's closing single mark, which its apostrophe key types after a letter, belongs inside words (German "Geht‘s" is one word, read as "geht's"), and with `ordinalPeriods` in `language.json` a period right after a digit ends no sentence (German "Am 3. "). `TypingTextContext`, `SentenceEnding`, and `TypingLanguage.startsSentence(after:)` take the rules; English's are `TypingTextRules.standard`, so English reads as before.
- German's dictionary, correction and completion rankers, autocorrect decision model, and empty accent overlay (`Tools/KeyVoxTypingModels`, trained on simulated typing), and its context model, sentence openers, word followers, unknown-word followers, and grammar words (`Tools/KeyVoxLanguageModel`), built on 2026-11-27; its dictionary leaves out the words Multilingual HateCheck's German slurs match.
- `WebEndings` chooses what a web address field's key types and offers when held as Apple's keyboard chooses them, measured on the iOS 27.2 simulator: the device region's list from Apple's keyboard files (`PredictiveData/web_endings.json`, 211 locales), its first ending on the key and the rest around it, two to the right, then the device languages' general endings and the keyboard languages' own that it lacks; each `language.json` names its Apple keyboard locale (`webEndingsLocale`), and the held-key lists no longer hold the web endings. On a US device typing English the key and its popup are as before.
- A `language.json` may name the mark the words the keyboard writes take for their apostrophe (`writtenApostrophe`, German "’", as Apple's German keyboard writes "geht’s"); corrections, suggestions, revisions, next words, and swiped words take it. English writes its dictionary's straight apostrophe as before.
- German's dictionary holds the contractions its written sources use, such as "geht's" and "gibt's", so a contraction typed without its apostrophe is restored, as Apple's German keyboard restores "gehts" as "geht’s".
- `TouchAlignmentScorer` aims a letter that has a key of its own, such as a German umlaut or Spanish "ñ", at that key, and only a letter without one at its plain letter's key; before, every accented letter was aimed at its plain letter's key, so a correctly tapped German "über" could be corrected to "aber". English, whose keys have no accented letters, scores as before.
- A letter only a held key's popup offers is aimed at the key held to pick it (`HeldKeyCharacters.letterKeysOfOfferedLetters`, `KeyCenterMap.offeringKey(of:)`), so a word with German "ß" picked from the "s" key keeps it.
- The words before the cursor are looked up with their apostrophes straight (`TypingTextRules.straightApostrophes`), as the dictionary and word lists write them, so after German "geht‘s" or "geht’s" the next words and the words' context are those after "geht's"; and a word kept with the language's apostrophe is learned with the typographic one (`TypingTextRules.typographicApostrophes`), so a German word typed with the apostrophe key is learned and offered.
- `KeyVoxPredictiveKeyboardResources.configure(bundleURL:)` lets a host outside an app bundle, such as the Android engine, point the package at its unchanged resource bundle, as `KeyVoxCoreResources` and `KeyVoxLinguisticsResources` do.
- The English files move to `PredictiveData/en` under plain names: `dictionary/`, `context_model.bin`, `correction_ranker.kvtr`, `completion_ranker.kvtr`, and `autocorrect_decision.kvtr`.
- `PredictiveData/en/dictionary` is rebuilt from SCOWL and OASST1 at pinned revisions and from Tatoeba's English sentences as of its 2026-07-18 export, checked against their recorded SHA-256; besides the words it leaves out as offensive (below), only the order its entries were written in and the write times in its header change.
- `PredictiveData/letter_layouts` holds one file per Apple layout name, with the letter rows of Apple's iOS 27.2 iPhone keyboard: QWERTY, QWERTZ, QWERTZ-German, AZERTY, AZERTY-French, QWERTY-Spanish, QWERTY-Accents, QWERTZ-Accents, and Dvorak. Each row lists its character keys, shift and delete keys, and padding, with their widths in letter keys, and each file says whether a keyboard draws shift and delete across the padding beside them (`shiftAndDeleteFillPadding`): QWERTY does, as English's keyboard always has; the others leave Apple's gap.
- `LetterKeyLayout.bundled(identifier:)` reads one; `LetterKeyLayout` gains its `identifier`, its `rows` (`LetterKeyRow`), its `width` in letter keys, and `shiftAndDeleteFillPadding`, and its `defaultGeometry` places the layout's letters where Apple's keyboard draws them.
- A language's `language.json` names its `defaultLetterLayout` and Apple's `alternativeLetterLayouts` in Apple's order in place of its own letter rows; `TypingLanguage.letterLayout` is the default layout and `TypingLanguage.alternativeLetterLayouts` names the others. English shows QWERTY and lists AZERTY, QWERTZ, and Dvorak.
- The `KeyVoxTypingLanguageCatalog` product lists the typing languages a copy of `PredictiveData` holds and the letter layouts each offers, reading only each language's `language.json`, so a host that does not type can list them without the package's data: `TypingLanguageCatalog(predictiveDataURL:)`, `TypingLanguageCatalog(containingBundleURL:)` for the copy inside another app or extension bundle (`TypingLanguageCatalog.resourceBundleName`), and `TypingLanguageCatalog.bundled()` for the package's own. `TypingLanguageLetterLayouts` reads a language's identifier, default layout, and alternatives, and `TypingLanguage` reads them through it; `TypingLanguage.letterLayouts` and `TypingLanguageLetterLayouts.letterLayouts` name every layout the language offers, the default first. `TypingLanguage.bundled(identifier:letterLayout:)` loads a language in another layout it offers, so its letter rows, where the engine aims taps before the keyboard reports its keys, and the keys swipes are read on all follow that layout; a layout the language does not offer throws `PredictiveKeyboardError.invalidLetterLayout`.
- `PredictiveKeyboardError.invalidLetterLayout` reports a layout file that does not decode, names another layout, or has rows of different widths.
- `PredictionComputer.swipeWords(for:previousWords:wordCase:limit:)` decodes a swipe's `SwipeTouchSample` path into ranked words, written as typing writes them: text replacement shortcuts expand, the user's words take their entry's form, learned words and learned capitals apply, and `SwipeWordCase` carries the shift state; `swipeCandidates(for:previousWords:)` returns the ranked spellings with their scores.
- The search covers the typing language's dictionary and swipe vocabulary through a memory-mapped key-path trie (`PredictiveData/en/swipe_lexicon.kvsl`, built by `SwipeLexiconBuilder` from `SwipeVocabulary.lexiconWords(of:)`) and the user's own words beside it: KeyVox Dictionary entries with contact names among them, text replacement shortcuts, and offered learned words.
- The bundled English swipe model (`swipe_encoder.kvsw` and `swipe.json`; a model may add an optional `swipe_decoder.kvsd`, which the English one runs without) runs from its memory-mapped fp16 weights with Accelerate's current BLAS interface, and with plain Swift where Accelerate is missing, such as Android; it matches the swipe model tools' reference decoding on swipe.futo.org validation swipes.
- Candidates rank by the model tools' tuned score plus how much likelier the words before make them (`ContextLanguageScorer`); words a swipe cannot tell apart because their key paths are the same, such as "to" and "too", are ordered among themselves: a loop around a key credits each word that has its letter exactly twice there, never one with it three times, and a word adding letters where no loop was read comes after its twins whatever its loops, weighed there, for a doubled letter, only against twins with the same circled letters, and for a tripled one against every twin with it fewer times, whatever the words before (`SwipeKeyLoop`, `loops` in `swipe.json`), and a squiggle over a key, a quick back-and-forth zigzag across it, counts as a loop there in every one of these rules, read only where no plain swipe of the measured ones reads as one (`SwipeKeySquiggle`, `squiggles` in `swipe.json`); a word a loop credits loses to a word on the same keys that doubles a letter where no loop was read and lacks a circled double, when that word is written `misspellingRatio` times as often, so a loop read where the finger merely turned keeps "dropped" rather than "drooped", at the cost of rare circled words such as "fess" giving "fees"; without one, twins the dictionary or swipe vocabulary has are left to their scores and the words before, counted `samePathContextWeight` times among them, unless one is written `misspellingRatio` times as often as the other, which then wins whatever the words before, so "is" never gives "iss", so "as soon" gives "soon", "my son" gives "son", "very good" gives "good", "me too" gives "too", and "turn off" gives "off", while a letter only the user's own words double is never added, so a contact's "Mann" stays "man" whatever the words before, and a word the bundled lexicon and the user's words both have ranks among its twins by the lexicon's spellings; a letter three times or more, or a double against a twin only the user's words have, is added only when that twin is a misspelling written `misspellingRatio` times less often (`SwipeTwinFacts`, `swipe.json`).
- `SwipeGate` decides which fingers are swiping rather than tapping, so fast taps, rolls, and overlapping two-thumb taps stay taps: a finger meeting the swipe threshold is a swipe once it stays down a moment longer or slows into its lift, and one lifting at speed right after the threshold is a tap when another finger lands soon after; `isTraveling` tells a host when a finger that may still swipe has moved far enough to show a swipe beginning, and `touchStopsSwiping` keeps a finger something else took, such as a held key's popup, from swiping while it stays down, so a finger landing beside it never swipes.
- Swipes decode to the English swipe vocabulary (`PredictiveData/en/swipe_vocabulary.txt`), one word per line with its probability on the dictionary's 0-255 scale, likeliest first, built by `Tools/KeyVoxLanguageModel`: 22,459 words people write that the dictionary lacks, from YouTube-Commons, OASST2, and Tatoeba, such as "haha", "hahaha", "omg", "lmao", "cuz", and "anyways", British spellings, and names; typing never offers its words.
- The English swipe vocabulary adds 3,860 words of the sentences in swipe.futo.org's training split that the dictionary and its other words lack, after them at their lowest probability: names such as "Derbyshire" and hyphenated words such as "well-known", written as the sentences write them. With 3,861 of them, before the words left out as offensive, the swipe lexicon held 133,299 words, and on swipe.futo.org's test split, with the words before each swipe, 92.62% of swipes decoded to their word first, from 92.26%.
- Words whose key paths differ only in their first key rank by where the swipe landed and the words before (`SwipeLandingKey`, `landing` in `swipe.json`): every swipe's landing counts, wherever the swipe lifts, each word losing the natural log of how much less likely the landing is for its first key, with landings spread around the key they mean as a bell curve and a few landing anywhere, both measured on swipe.futo.org's validation swipes, so a swipe from "y" to "o" gives "yo" rather than "to" and one from "u" to "s" gives "us" rather than "is", as the system keyboard does, also when it lands off its key's center toward the other key or lifts loosely; a landing halfway between the two keys favors neither. Among such words the words before count `firstKeyContextWeight` rather than the context weight. They only trade places among themselves, after the words before are weighed, so the scores they hold and every ranking outside them stay as scored. Of swipe.futo.org's 67 training and validation swipes of "us", 59 give "us".
- Words whose key paths differ only in their last key rank by where the swipe lifted (`SwipeLiftKey`, `lifting` in `swipe.json`): a word whose last key lies `farDistance` key pitches or more from the lift never ranks above a word ending on a key the swipe lifted on, within `nearDistance`, however much likelier it is, so a swipe from "h" that lifts on "i", its edges included, ranks "hi" above "he", which the model, having seen few swipes of "hi", otherwise reads a loose swipe as. The lift counts only once it lies more than `nearDistance` from where the swipe landed, as a lift nearer that may never have left the first key. Such words move only among themselves, so the scores they hold and every ranking outside them stay as scored, and a word changes only when its last key lies that far from the lift and another of them ends on a key the swipe lifted on. Measured on swipe.futo.org's training swipes, nineteen in twenty lifts lie within about one key pitch of their word's last key and one in three hundred three or more; on its English validation and test splits top-1 measures 92.86% and 92.55%, against 92.87% and 92.56% without the rule.
- The English dictionary and swipe vocabulary leave out every word that a pinned profanity list's English terms tagged racial or anti-LGBTQ, or religious at strong severity or above, match, with their plural and possessive forms (`Tools/KeyVoxTypingModels/offensive_words.py`): 66 dictionary words, with the 13 word pairs holding them, and 7 swipe vocabulary words, so no swipe gives one. Every other word and its probability stays as it was, the rankers learn from the dictionary as counted and are unchanged, and the swipe lexicon holds 133,226 words, with which swipe.futo.org's validation and test splits measure as before.
- The bundled English swipe model is the encoder fine-tuned a second time for ranking (`r3-ft2` of `Tools/KeyVoxSwipeModel`), the same size and format, with its tuned scoring, the frequency weight lowered so a swipe from one key's center to another's still gives the word on those keys, a context weight of 0.7, and a beam of 200 key-path prefixes. With it and the landing rule, 92.56% of swipe.futo.org's test swipes decode to their word first.
- `PredictiveTypingSession.swipeEdit(word:textBeforeCursor:selectedText:textAfterCursor:)` inserts a swiped word with no space after it, as the system keyboard does, unless a word follows the cursor; a word swiped right after it, or right after a mark a picked word is spaced away from, goes in after a space, and none goes in at the start of the text or after a space. `endsWithSwipedWord(textBeforeCursor:)` tells whether the text before the cursor still ends with what the swipe inserted, the space before a following word included, which a word boundary ends as swiped, inserting only the separator with no autocorrection, revision, or learning; `swipedWordLetterEdit(letter:textBeforeCursor:)` puts a space before a letter tapped right after it, as the system keyboard does, unless the swipe put a space after its word; `forgetSwipedWord()` ends that record, as when the cursor or the field moves; and `previousWords(beforeSwipeAfter:selectedText:)` gives a swipe the words before it, that word among them.
- `PredictiveTypingSession.swipedWordDeleteEdit(textBeforeCursor:selectedText:)` deletes a swiped word whole when delete is pressed right after its swipe, as the system keyboard does: what the swipe inserted goes in one press, the space it put after the word before a following word included, while the space it put before the word stays; it applies only while the text before the cursor still ends with what the swipe inserted and nothing is selected, and asking ends it, so the next press deletes as usual. `endSwipedWordDeletion()` ends it when the user does anything else first, keeping the swiped word's record so the next swiped word is still spaced from it; anything that ends the record ends it too.
- `PredictiveKeyboardError.invalidSwipeModel` reports a damaged or mismatched swipe model file.
- `TypingLanguage.offersSwipeTyping` says whether a language bundles a swipe model (`swipe.json`, its encoder, and its swipe lexicon); `PredictionComputer.swipeCandidates` and `swipeWords` give no words in a language without one, so it is typed by tapping alone.
- A swipe form keeps the accents of the letters the language's swipe model has keys of their own for, such as German ä, ö, and ü and Spanish ñ, and writes a letter its `swipe.json` names in `spelledLetters` as the letters people swipe for it, French "œ" as "oe" (`SwipeLetterForm.Letters`, `SwipeLetterForm.form(of:letters:)`, `SwipeModelSettings.formLetters`); English's forms are unchanged.
- On a letter layout without a key of its own for one of the model's letters, such as German's QWERTZ, QWERTY, and AZERTY, that letter is swiped on its base letter's key: it takes that key's score, and a key path moving between two letters on one key takes a blank between them as a repeated letter does (`SwipeKeys`).
- German, French, and Spanish bundle swipe models: each folder's `swipe.json` is English's with the language's letters (German `abcdefghijklmnopqrstuvwxyzäöü`, Spanish with ñ, French with `spelledLetters`), and its `swipe_encoder.kvsw` the English encoder fine-tuned once more to rank the swiped word first on swipes of English moved onto the keyboard's other letter layouts (`k1` of `Tools/KeyVoxSwipeModel`, `rank_layouts.py`), one file for French and Spanish; German's is `k1` fine-tuned further on English swipes made into German words on German's layouts (`g6`, `retarget_swipes.py`), with frequency weight 0.055 and length bonus 2.8 in its `swipe.json`; English keeps `r3-ft2`. Their swipe lexicons are built from their dictionaries and swipe vocabularies (German 102,126 words, French 59,962, Spanish 74,670, `Tools/KeyVoxLanguageModel`), which leave out the words their dictionaries leave out: German 320,467 words in 22,075,746 bytes, French 223,582 in 11,034,540, Spanish 310,858 in 14,390,581.
- On swipe.futo.org's German, French, and Spanish swipes, half the recording sessions held out (`KeyVoxTypingHarness swipe-accuracy`, words before included), the bundled models decode 91.06% of German swipes first (88.43% with the English encoder), 92.40% of French (87.29%), and 95.20% of Spanish (93.71%); English decodes 92.56% of its test split, as before.
- A regional variant's `language.json` may name `sharedDataFolder`, the `PredictiveData` folder whose dictionary, context model, rankers, accent overlay, word lists, and swipe files it uses where its own folder has none (`TypingLanguageResources`), so a variant bundles its own rules and only the data it needs of its own; its words spelled with capitals come from the list of the folder its dictionary comes from.
- A language's `quotationMarks` may name `spaceInsideDouble`, the space the quote key types after its opening mark and before its closing one (`SmartQuotes`).
- French (`PredictiveData/fr`): its `language.json`, measured on Apple's French (France) keyboard on iOS 27.2: AZERTY-French, then AZERTY, QWERTY-Accents, QWERTY, and QWERTZ; Apple's French letters (a–z and à â æ ç è é ê ë î ï ô ù û ü ÿ œ) as edit letters; no always-capitalized words; ‘ ’ and « » with a no-break space inside, as the quote key types `« oui »`; and its held-key characters, from Apple's French plists and drawn in the order Apple's French keyboard draws them.
- French's word-ending, picked-word-space, spaced-from-picked-word, and no-next-word character lists, as Apple's French (France) keyboard spaces its punctuation: a word picked from the bar keeps its space before `:`, `;`, `?`, and `!`, and a hyphen carries the word on.
- `TypingLanguage.accentKey` (`AccentKey`, from `language.json`'s `accentKey`) drives the accent key some letter layouts draw beside the letters, as Apple's keyboard does: `mark(after:dictionary:)` says what it shows and types after the text, and `edit(placing:after:)` puts a mark on the letter before the cursor; `PredictionComputer.accentKeyMark(after:)` answers with the dictionary's words, asking it with the word's apostrophes written straight, as it writes them, so a word after the keyboard's curly apostrophe gets the same mark. French describes its AZERTY-French key, with its popups for each mark it shows, and names `fr_FR` as its `webEndingsLocale`, whose web endings `WebEndings` adds to the region's.
- In a language whose quote key types a space inside its marks (`spaceInsideDouble`), its opening mark keeps a sentence start only together with that space (`TypingTextRules.spacedOpeningMark`), so French "«" picked from the quote key's popup starts the word in lowercase, as on Apple's French keyboard.
- A letter only a held key's popup offers is aimed at the key held to pick it (`HeldKeyCharacters.letterKeysOfOfferedLetters`, `KeyCenterMap.offeringKey(of:)`), so a word with French "œ" picked from the "o" key keeps it instead of being corrected to the word with "o".
- `ContestedTap.OtherKey.accentKey`: a tap on the language's accent key goes to the nearby letter, before a word or inside one, unless what the key would leave is a real word or begins one and is likelier.
- French's language data, built by `Tools/KeyVoxLanguageModel` from Tatoeba, OASST2, WildChat, 88milSMS, YODAS2, and YouTube-Commons (393,698,831 words): `context_model.bin`, `sentence_openers.txt`, `word_followers.txt`, `unknown_word_followers.txt`, and `grammar_words.txt`; its words spelled with capitals are `KeyVoxLinguistics`' `capitalized_spellings_fr.txt`.
- French (Canada) (`PredictiveData/fr-CA`), measured on Apple's French (Canada) keyboard on iOS 27.2: QWERTY-Accents, then QWERTY, AZERTY, and QWERTZ; France's letters, quotation marks, accent key, and held-key characters, which Apple's keyboard shares, with `fr_CA` as its `webEndingsLocale`, which offers `.ca` in a US region where France offers `.fr`; a word picked from the bar loses its space before `-`, `/`, `:`, `;`, `?`, and `!`; and France's dictionary, models, and word lists through `sharedDataFolder`.
- French's dictionary (163,620 words, 159,997 word pairs, and 60,000 three-word sequences), correction and completion rankers, and autocorrect decision model, built by `Tools/KeyVoxTypingModels` and trained on simulated French typing, and an empty accent overlay, as the dictionary holds the accented words. The dictionary leaves out the slurs of Multilingual HateCheck's French dataset that target the groups the English list's left-out tags name, and every word pair holding one.

- `PredictiveData/es` adds Spanish, as Apple's Spanish (Spain) keyboard was measured on iOS 27.2 (Apple's data maps the language "es" to that keyboard): its `language.json` shows QWERTY-Spanish and lists QWERTY, AZERTY, and QWERTZ, edits try the letters of Apple's Spanish exemplar characters with á, é, í, ó, ú, ü, and ñ, its quote keys type “ ” and ‘ ’, and no word is always written with capitals; its held-key characters are Apple's Spanish popups as the phone draws them, the key's own letter first, ñ left off the n key, ª and º last, d with đ, l with l·l, ordinals on the digits ("2º", "2ª", and "0ª ° 0º" on zero), and `es_ES` as its `webEndingsLocale`; its spacing character lists are English's but where Apple's Spanish keyboard spaces punctuation otherwise: a word picked from the bar keeps its space before an apostrophe, and the bar offers no next words right after ":"; and its language data, built by `Tools/KeyVoxLanguageModel` from Tatoeba, OASST2, WildChat, YODAS2, and YouTube-Commons: the context model, the sentence openers (tuned against Apple's Spanish suggestion bars), the word followers, the unknown-word followers, and the grammar words, with its capitalized spellings in `KeyVoxLinguistics`, all from counts that take the written sources (Tatoeba, OASST2, and WildChat) 20 times and the speech transcripts once, and a context model of 240,000 words, 2,000,000 word pairs, and 2,000,000 three-word sequences; and its typing models, built by `Tools/KeyVoxTypingModels` from that language data with rankers trained on simulated typing: the dictionary of the vocabulary's 236,188 words with LatinIME's `es` locale, the correction and completion rankers, the autocorrect decision model, and an empty accent overlay, as the dictionary holds the accented words.
- A language's `language.json` may name `sentenceOpeningMarks` (`TypingTextRules.sentenceOpeningMarks`), the marks that open a sentence before its first word: typed where a sentence starts, the sentence still starts after them, as after an opening quotation mark. Spanish names "¿" and "¡", so "¿" at the start of the text or after "Hola. " leaves the next word starting a sentence, as Apple's Spanish keyboard capitalizes "¿Cómo", while "Hola, ¿" goes on with the sentence. `TypingLanguage.startsSentence(after:)` reads them, through `TypingTextContext.startsSentence(after:rules:)`; a language without them starts sentences as before.
- Right after one of the typing language's sentence opening marks where a sentence starts, the suggestion bar offers the openers after that mark: `sentence_openers.txt` may hold `opening <mark>` lines, `SentenceOpeners.words(after:openingMark:)` reads them, and `PredictionRequest.sentenceOpeningMark` carries the mark before the cursor. Spanish offers question words after "¿", as Apple's Spanish keyboard does; a language without opening marks offers its openers as before.
- `PredictiveData/es-419` adds Latin American Spanish, as Apple's Spanish (Latin America) keyboard was measured on iOS 27.2: Spanish's layouts, letters, quotes, and sentence opening marks; Spanish's held-key characters without the `l·l` popup, which only Apple's Spain keyboard has; `es_419`, the locale of Apple's Latin American keyboard, as its `webEndingsLocale`; and Spanish's spacing character lists, as Apple's Spain and Latin American keyboards space punctuation alike. It uses Spain Spanish's dictionary, context model, rankers, word lists, and sentence openers through `sharedDataFolder`.
- A known name, such as a contact's, that is an everyday word of any of the user's typing languages is only kept as typed in every one of them, as in its own language, and one that is such a word written without its apostrophe is left out: `EverydayKnownNames(knownNames:languages:)` checks the names against each language's dictionary opened on its own (`TypingLanguageDictionary`, native `KVPKDictionaryOpen`, `KVPKDictionaryHasWord`, and `KVPKDictionaryClose`), skipping the spellings a language writes only with capitals, and lets each go once checked, so no other language's engine or files stay loaded; `PredictionComputer.updateVocabulary(_:everydayKnownNames:)` takes the result. Before, a name such as an English everyday word was used as a one-word entry in German, Spanish, or French, coming up in suggestions and swipes and drawing corrections toward its capitals.
- The `KeyVoxTypingSimulation` product types sentences through `PredictiveTypingSession` the way the keyboard does: `KeyboardLayoutModel` lays out the KeyVox letter page from a typing language's letter layout, and `SessionTyper` taps each planned letter at its key's center plus its offset in key pitches, resolves taps on other keys as the keyboard does, picks a letter only a key's held popup offers from that popup, taps the character the language's accent key shows on the accent key, which types what the keyboard's accent key does there, types a character no key of the letter page types, such as a sentence opening mark, as from a symbol page, taps space after each word, and returns the text and the suggestion bar at the points asked for (`SessionTyper.BarPoint`). `TypingRegressionCase` and `TypingRegressionFixture` hold and read a typing language's regression cases. `Tools/KeyVoxTypingHarness` moves its keyboard and typing session typer here, so it and the package's typing regression check type the same way.

### Notes

- `2.0.0` changes public API: hosts create the engine and the typing session with a `TypingLanguage`, and call `WordCasing` and `SmartQuotes` through it. English typing is unchanged: its dictionary has the same words, word pairs, and three-word sequences at the same probabilities, the correction and completion rankers, the autocorrect decision model, and the accent overlay are the same bytes, and its letters sit where they did.
- The package requires macOS 13.3, the first release with Accelerate's current BLAS interface; the iOS minimum is unchanged.
- The bundled LatinIME native target builds optimized (`-O2`) in debug builds too, so the typing regression check types every language in seconds, four times faster than unoptimized; release builds are unchanged.

## [1.1.0] - 2026-11-14

A held key can offer the web endings in a fixed order, as the system keyboard's web address and email keys do.

### Includes

- `HeldKeyCharacters.Direction` gains `centered`: the popup keeps the listed order, the key's own text over the key as far as the keyboard allows, sliding along to stay on it.
- `HeldKeyCharacters.Offer.ownIndex` says where the key's own text is among the characters; it is the first in a popup toward a side.
- The bundled list offers the web endings for the common web ending's key.

### Notes

- `1.1.0` adds public API (`Direction.centered`, `Offer.ownIndex`); existing offers and hosts work unchanged, and a host shows the web endings by looking up the common web ending's key.

---

## [1.0.5] - 2026-11-11

A word typed right before another word is suggested for on its own, as on the system keyboard.

### Includes

- When the user taps every letter of the word before the cursor and another word follows right after it, the bar suggests for the typed letters alone, and a pick replaces only them and keeps the following word.
- A word the cursor was moved into is still suggested for as a whole: `TypedWordTouches` drops its touches when a cursor move puts letters it recorded after the cursor, while deleting a letter keeps the touches of the letters before it; `PredictiveTypingSession.textDidChange` takes the text after the cursor to tell the two apart.

### Notes

- `1.0.5` adds an optional `textAfterCursor` to `PredictiveTypingSession.textDidChange` and an optional `restOfWord` to `TypedWordTouches.synchronize`; existing calls compile unchanged, and keyboard hosts pass the text after the cursor to get the new behavior.

---

## [1.0.4] - 2026-11-06

Capitalized spellings now come from the shared language package.

### Includes

- `EnglishPredictiveEngine.capitalizedSpellings` now uses `CapitalizedSpellings` from `KeyVoxLinguistics`, which owns the bundled list, so the keyboard and dictation share one list.

### Notes

- `1.0.4` moves `CapitalizedSpellings` to `KeyVoxLinguistics`; its API is unchanged, and keyboard hosts that name the type import `KeyVoxLinguistics`.

---

## [1.0.3] - 2026-10-29

A next-word bar that keeps offering three words while the user picks its words in a row, and autocorrection that fixes a real word typed with two keys a key off without dropping a letter the user tapped.

### Includes

- While the user picks from the bar in a row, a word with fewer than three new next words is followed by what usually follows such a word (`UnknownWordFollowers`), after its own next words and before any that would repeat a pick.
- Filling words never repeat a word already on the bar or a pick, by the same rule as `RepeatedPicks`.
- `SuggestionBar.slotCount` owns how many words the bar shows, and `SuggestionBarComposer` uses it.
- Space now considers dictionary words that differ from the typed word in two letters, each a neighbor of the key tapped in its place (`NeighborKeySlips`), so a word typed with the hand a key off can be corrected to the word meant, while a real word typed as meant stays as typed.
- A word the bundled dictionary knows is never replaced by a word that drops one of its tapped letters, at space or once the next word is typed, as on the system keyboard.

### Notes

- `1.0.3` changes no public API, so keyboard hosts need no changes.

## [1.0.2] - 2026-10-27

Taps on the delete key that always delete, so a press near its edge in the middle of a word no longer types the letter beside it.

### Includes

- `ContestedTap.OtherKey` gains a `delete` case, separate from shift, 123, and the globe.
- `ContestedTapPolicy.keepsOtherKey(_:startsWord:landedOnOtherKey:)` now takes the other key and keeps delete for any touch on the key itself, inside a word or at its start.
- A touch in the gap beside delete is still judged against the nearby letters as before.
- Added regression coverage for touches on and beside delete inside a word.

### Notes

- `1.0.2` changes `keepsOtherKey` to take the other key, so keyboard hosts pass the key the tap landed on and report delete as `.delete`.

## [1.0.1] - 2026-10-23

Sentence starts that hold through quotation marks, so the keyboard capitalizes the first word inside or after a quote.

### Includes

- `TypingTextContext.startsSentence(after:)` now reads the text right before the cursor, including the space after a sentence end, and owns the rule that a sentence starts only after that space or a line break.
- An opening quotation mark typed after a sentence end, at the start of the text, or at the start of a line keeps the sentence start, and a closing quotation mark after a period, question mark, or exclamation mark keeps the sentence end before the space that follows it.
- Quotation marks are recognized by their Unicode quotation-mark property, covering straight, smart, and single marks.
- Added regression coverage for sentence starts around the marks the quote keys type.

### Notes

- `1.0.1` moves the full sentence-start decision for automatic capitalization into the package, so keyboard hosts pass the text before the cursor as it is.

## [1.0.0] - 2026-10-13

Initial shared typing prediction and correction system for KeyVox keyboards, matched against the measured behavior of the iOS system keyboard.

### Includes

- Portable English prediction engine built on AOSP LatinIME with KeyVox ranking, bundled language data, and a licensed context model.
- Noisy-channel autocorrection that weighs where each tap landed against how likely each word is in context, with missing-space splits, previous-word revision, and near-miss taps on space, shift, and delete.
- Autocorrection on space, return, and every character that ends a word on the system keyboard.
- Word completions, next-word predictions, sentence openers, and next words that vary across picks made in a row.
- Personal vocabulary from contacts, KeyVox Dictionary words and phrases, and text replacements, spelled with their capitals; common words among them are corrected as ordinary typing.
- Partly typed personal words completed on space only when they fit the words before at least as well as the correction.
- Suggestion taps that place the space around marks as the system keyboard does, and no suggestions right after the marks where it shows none.
- Autocorrections kept when the separator after them is deleted, with the typed words offered in the suggestion bar to put back.
- Typing memory for turned-down corrections, learned words, and learned capitals, with a saved file the host app can reset.
- Smart quotes, press-and-hold characters with system keyboard popup layout, and bundled character lists for typing rules.
- Deterministic regression coverage for corrections, suggestions, personal words, typing memory, held keys, and character lists.

### Notes

- `1.0.0` establishes the UI-independent typing source of truth consumed by the KeyVox keyboard hosts; corrections and predictions are English only.
