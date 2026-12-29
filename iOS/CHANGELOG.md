# Changelog

All notable changes to this project will be documented in this file.

The format loosely follows Keep a Changelog and the project uses semantic versioning.

---

## [1.10.1] - 2026-12-29

Makes KeyVox Vibes free on iPhone and iPad, speeds up rewrites, and improves keyboard, dictation, and download reliability.

### Changed

- KeyVox Vibes is free on iPhone and iPad, with no purchase or trial required.
- Casual and Polished rewrites finish faster and do a better job correcting misheard words, misplaced punctuation, and stumbles.
- Speak's engine download is now 404 MB, down from 670 MB.
- Long dictations and large personal dictionaries take less time to process, and interrupted recordings save faster.
- The Clips drawer skips unnecessary reloads when you return to KeyVox or save an edit.

### Fixed

- Fixed the keyboard closing after typing in multiple apps.
- Fixed rewrites dropping passages from long dictations, changing prices, times, decimals, or measurements, and keeping the original time after you corrected it.
- Fixed interrupted model downloads starting over. KeyVox also checks for enough free space before downloading the Vibes model.
- Fixed Scratch and Clips changes getting stuck after a deletion on another device.

### Package versions

KeyVox iOS 1.10.1
  KeyVoxClips              1.0.1
  KeyVoxCore               1.4.0
  KeyVoxEmoji              2.0.0
  KeyVoxKeyboardThemes     2.0.0
  KeyVoxLinguistics        1.3.0
  KeyVoxLocalInference     1.0.6
  KeyVoxModels             1.0.0
  KeyVoxParakeet           1.1.1
  KeyVoxPredictiveKeyboard 2.2.0
  KeyVoxPromotions         2.0.0
  KeyVoxState              1.0.0
  KeyVoxStyleRewrite       1.2.1
  KeyVoxSync               1.1.0
  KeyVoxTTS                3.0.0
  KeyVoxTextComposition    1.1.0
  KeyVoxVibesAdapters      1.0.6
  KeyVoxVoiceActivity      1.2.2
  KeyVoxWhisper            1.2.1

---

## [1.10.0] - 2026-12-21

Adds Scratch, a page to write or dictate anything, and Clips, saved text you can insert from your keyboard.

### Added

- Added Scratch, a full-screen page for writing or dictating anything that saves as you type and shows word and character counts.
- Added Clips: save the Scratch page as a clip with its own shape and color, then star, reorder, edit, and delete clips from the Clips drawer.
- Added a Clips button for the keyboard toolbar that opens your starred clips and Scratch in place of the keys. Tap one to insert its text, or press and hold the button to insert the first one.
- Added Clips filters for color and shape, plus Scratch on the keyboard.
- Added iCloud sync for Scratch and Clips, with their text stored encrypted.
- Added a one-time introduction to Scratch and Clips that guides you through saving a first clip and adding Clips to your keyboard.
- Added German, Spanish (Spain and Latin America), and French (France and Canada) translations for Scratch and Clips.

### Changed

- Changed the Speak reader to open in the Sepia theme until you pick another.
- Changed the session button on Home to have no color tint while it is off.

### Fixed

- Fixed the Vibes key stretching across the gap of the split keyboard.
- Fixed Home expanding out of the corner of the screen when KeyVox launches.
- Fixed the Speak transcript overlapping the latest transcription and the progress bar jumping when Speak stops.
- Fixed toolbar and tab bar buttons responding to taps behind an app or model update prompt.
- Fixed introduction sheets leaving no space under their buttons on iPhones with a Home button.

### Package versions

KeyVox iOS 1.10.0
  KeyVoxClips              1.0.0
  KeyVoxCore               1.3.18
  KeyVoxEmoji              2.0.0
  KeyVoxKeyboardThemes     2.0.0
  KeyVoxLinguistics        1.2.0
  KeyVoxLocalInference     1.0.5
  KeyVoxModels             1.0.0
  KeyVoxParakeet           1.1.1
  KeyVoxPredictiveKeyboard 2.1.0
  KeyVoxPromotions         2.0.0
  KeyVoxState              1.0.0
  KeyVoxStyleRewrite       1.2.0
  KeyVoxSync               1.0.0
  KeyVoxTTS                2.0.0
  KeyVoxTextComposition    1.1.0
  KeyVoxVibesAdapters      1.0.5
  KeyVoxVoiceActivity      1.2.1
  KeyVoxWhisper            1.2.1

---

## [1.9.1] - 2026-12-09

Starts dictation on the first mic tap when Bluetooth audio is connected.

### Fixed

- Fixed the keyboard's first mic tap not starting dictation in KeyVox when Bluetooth audio was connected.

### Package versions

KeyVox iOS 1.9.1
  KeyVoxCore               1.3.17
  KeyVoxEmoji              2.0.0
  KeyVoxKeyboardThemes     2.0.0
  KeyVoxLinguistics        1.1.0
  KeyVoxLocalInference     1.0.5
  KeyVoxModels             1.0.0
  KeyVoxParakeet           1.1.1
  KeyVoxPredictiveKeyboard 2.1.0
  KeyVoxPromotions         2.0.0
  KeyVoxState              1.0.0
  KeyVoxStyleRewrite       1.2.0
  KeyVoxTTS                2.0.0
  KeyVoxTextComposition    1.1.0
  KeyVoxVibesAdapters      1.0.5
  KeyVoxVoiceActivity      1.2.1
  KeyVoxWhisper            1.2.1

---

## [1.9.0] - 2026-12-07

Speaks faster with a full-screen reader, a Speak Anywhere shortcut, and more voices, lets you customize the keyboard toolbar, and hears quiet speech better.

### Added

- Added a customizable keyboard toolbar: add, move, and remove buttons from the new Toolbar screen in Keyboard settings, with an Add a Button gallery that has search, groups, and a description for each button.
- Added toolbar syncing through iCloud, with left-handed users starting on a flipped toolbar.
- Added Auto-Capitalization and Auto-Correction toolbar buttons.
- Added microphone button styles: Large Circle, Small Circle, and Square.
- Added a New marker on toolbar buttons an update adds.
- Added Speak Anywhere, a shortcut that speaks copied text without opening the app, with a setup guide for the Action Button and a Speak Anywhere row in Speak settings.
- Added a full-screen Speak reader with playback controls and look presets for text size, theme, font, and line spacing that sync through iCloud.
- Added ten Speak voices: Alice, Jane, Juniper, Keaton, Link, Luke, Missy, Nathan, Violet, and Xavier.
- Added a Voices screen for setting up the Speak engine and adding, choosing, and deleting voices, with each voice's real download size.
- Added sharing a finished Speak's audio from the Home card.
- Added scrubbing Speak on Home while it is still generating.
- Added a 30 minute choice to Speak Timeout.
- Added a page that shows how to let KeyVox paste from other apps, shown once after Speak first reads text copied in another app.
- Added a one-time sheet that shows people who already set up Speak that it's faster now.

### Changed

- Changed Speak to start in seconds every time, replacing Fast Mode and the preparation screen.
- Changed Speak to keep generating in the background more reliably.
- Changed every Speak voice to play at the same loudness.
- Changed Copy in the Home transcript boxes to a round icon button, with the boxes redesigned around their buttons.
- Changed the Home Speak voice name to show the Speak voice mark.
- Changed the left-handed setting to a Left-Handed Number Pad toggle in the Split Keyboard card.
- Changed setup on iPhones with a hinge to skip the Action Button steps.
- Changed spoken lists to allow items with several sentences, keeping everything after the last number in the last item.
- Changed the Vibes and Speak sheets to wrap their text and show the app's page dots.
- Removed the Jordan and Jon voices.

### Fixed

- Fixed quiet and soft speech being missed or cut short in dictation.
- Fixed a letter tapped in place of the space between two words being corrected into one longer word.
- Fixed holding a KeyVox Dictionary word in the suggestion bar not letting a turned-down correction come back.
- Fixed a stopped Speak replaying when a car or headset connected over Bluetooth.
- Fixed an earlier stop silencing the next Speak.
- Fixed paused audio playing ahead of the next Speak.
- Fixed a scroll starting on the Speak playback bar not scrolling Home.
- Fixed Speak making Home stutter while it played.
- Fixed French and Spanish wording on the Voices screen.

### Package versions

KeyVox iOS 1.9.0
  KeyVoxCore               1.3.17
  KeyVoxEmoji              2.0.0
  KeyVoxKeyboardThemes     2.0.0
  KeyVoxLinguistics        1.1.0
  KeyVoxLocalInference     1.0.5
  KeyVoxModels             1.0.0
  KeyVoxParakeet           1.1.1
  KeyVoxPredictiveKeyboard 2.1.0
  KeyVoxPromotions         2.0.0
  KeyVoxState              1.0.0
  KeyVoxStyleRewrite       1.2.0
  KeyVoxTTS                2.0.0
  KeyVoxTextComposition    1.1.0
  KeyVoxVibesAdapters      1.0.5
  KeyVoxVoiceActivity      1.2.1
  KeyVoxWhisper            1.2.1

---

## [1.8.0] - 2026-11-30

Types and swipes in German, Spanish, and French alongside English, splits the keyboard on an open iPhone Duo, and keeps the emoji keyboard's memory in check.

### Added

- Added typing in German, Spanish (Spain and Latin America), and French (France and Canada) alongside English, with autocorrect, completions, and next-word suggestions for each.
- Added several typing languages at once: pick them and their order in Keyboard settings, then slide across the space bar to switch, with the keys flipping into the new language's layout.
- Added Apple's letter layouts for every typing language, including QWERTZ, AZERTY, Spanish with ñ, layouts with accent keys, and Dvorak.
- Added the current language's code on the space bar when more than one typing language is selected.
- Added the French accent key, which puts the right accent on the letter before it or types an apostrophe.
- Added web address endings on German, Spanish, and French keyboards that follow the device region.
- Added swipe typing in English, German, French, and Spanish, with a swipe trail in the keyboard's theme and a Swipe Typing toggle in Keyboard settings.
- Added deleting a just-swiped word whole with one backspace.
- Added a split keyboard on the inner display of an open iPhone Duo in landscape: spread two fingers to split it and pinch to join it, with a Split Keyboard toggle in Keyboard settings.
- Added a Languages screen in Keyboard settings for typing languages and their layouts, with a video showing how to switch languages.
- Added a keyboard languages step to onboarding before turning on the keyboard, starting from the iPhone's language when KeyVox offers it.
- Added a 30 minute choice to Dictation Timeout.
- Added swipeable promotion cards on the Home tab, with buttons that open the matching screen and a close button on some cards.

### Changed

- Changed the recording indicator to react to your voice instead of loudness, so background noise without speech no longer moves it.
- Changed learned words, turned-down corrections, and learned capitals to be kept per typing language, with Reset Learned Words offering each language.
- Changed suggestions too long for their slot to show the end of the word, fading out its beginning.
- Changed emoji search and emoji suggestions to follow the keyboard's typing language.
- Changed the onboarding layout on short screens, at large text sizes, and on the folded iPhone Duo.

### Fixed

- Fixed the emoji keyboard's memory growing while browsing emoji.
- Fixed the keyboard staying stuck in space-bar trackpad mode when another finger touched the keys.
- Fixed keyboard dictation audio piling up in memory when transcription was slow.
- Fixed the last transcription disappearing after a dictation that heard no speech, failed, or was cancelled.
- Fixed a spoken letter followed by a word turning into a dictionary entry it doesn't sound like.
- Fixed laughter written with hyphens, such as "ha-ha", not being cleaned up like "haha".
- Fixed black corners flashing while moving between Settings pages.

### Package versions

KeyVox iOS 1.8.0
  KeyVoxCore               1.3.16
  KeyVoxEmoji              2.0.0
  KeyVoxKeyboardThemes     2.0.0
  KeyVoxLinguistics        1.1.0
  KeyVoxLocalInference     1.0.5
  KeyVoxModels             1.0.0
  KeyVoxParakeet           1.1.1
  KeyVoxPredictiveKeyboard 2.0.0
  KeyVoxPromotions         2.0.0
  KeyVoxState              1.0.0
  KeyVoxStyleRewrite       1.2.0
  KeyVoxTTS                1.1.1
  KeyVoxTextComposition    1.1.0
  KeyVoxVibesAdapters      1.0.5
  KeyVoxVoiceActivity      1.2.0
  KeyVoxWhisper            1.2.1

---

## [1.7.1] - 2026-11-22

Dictates right from the keyboard without opening the app, saves dictations cut off when the keyboard goes away, and removes a long pause that could come before the first Whisper dictation.

### Added

- Added dictation from the keyboard without opening the app. When the app's dictation session isn't on, the keyboard records and transcribes on its own.
- Added rescued dictations: a dictation cut off when the keyboard is dismissed or the app you're typing in leaves the screen is still transcribed and offered in the suggestion bar, ready to insert with a tap.
- Added a spinner on the mic while keyboard dictation is starting.

### Changed

- Changed long-press Vibes changes to work without the app's dictation session running.
- Changed keyboard dictation to follow the Prefer Built-In Microphone setting.
- Changed the Dictation Timeout description to say it applies to dictation started with the Dictation Shortcut or from the Home tab.
- Changed the app to keep its dictation model loaded only while a dictation session is on.

### Fixed

- Fixed a long pause that could come before the first Whisper dictation.

### Package versions

KeyVox iOS 1.7.1
  KeyVoxCore               1.3.15
  KeyVoxEmoji              1.0.1
  KeyVoxKeyboardThemes     1.0.0
  KeyVoxLinguistics        1.0.2
  KeyVoxLocalInference     1.0.5
  KeyVoxModels             1.0.0
  KeyVoxParakeet           1.1.1
  KeyVoxPredictiveKeyboard 1.1.0
  KeyVoxPromotions         1.2.0
  KeyVoxState              1.0.0
  KeyVoxStyleRewrite       1.2.0
  KeyVoxTTS                1.1.1
  KeyVoxTextComposition    1.1.0
  KeyVoxVibesAdapters      1.0.5
  KeyVoxVoiceActivity      1.1.2
  KeyVoxWhisper            1.2.1

---

## [1.7.0] - 2026-11-17

Translates KeyVox into German, Spanish, and French, matches the keyboard to the text field you're typing in, and brings back the Live Activity on quick restarts.

### Added

- Added German, Spanish (Spain and Latin America), and French (France and Canada) to the app, keyboard, Share sheet, Live Activity, and Shortcuts, following the device language.
- Added a note wherever Vibes is offered that it rewrites English dictation only.
- Added keyboard layouts that match the focused text field: web address, web search, email, and post fields get their own bottom rows, and the return key shows the field's action.
- Added a number pad with phone keypad letters for numbers-only fields, sized like the system's with the globe key and no toolbar above it. The full-width iPad keyboard opens the numbers page instead.
- Added common web endings when holding the `.com` key, or the dot in an email or search field.

### Changed

- Changed suggestion-bar emoji that blend into dark keys to show a soft glow so they're easy to see.

### Fixed

- Fixed the Live Activity not coming back when dictation restarted right after ending a session from it, and staying on screen after closing KeyVox from the app switcher.
- Fixed dictations cut off by a phone call, alarm, or other audio interruption waiting until the app opened again instead of being inserted into the text field.
- Fixed multi-word dictionary entries replacing ordinary words that only share part of the entry, and numbers that count or order something.
- Fixed the keyboard growing larger with Display Zoom on, and the Vibes key's name getting cut off on narrow keys.
- Fixed a keyboard crash caused by broken layout constraints while a new keyboard replaced an earlier one.
- Fixed the Vibes examples overshooting and snapping back on the first tap after launch.
- Fixed the tab bar stretching across the screen with a black band at the top after unfolding iPhone Duo.

### Package versions

KeyVox iOS 1.7.0
  KeyVoxCore               1.3.15
  KeyVoxEmoji              1.0.1
  KeyVoxKeyboardThemes     1.0.0
  KeyVoxLinguistics        1.0.2
  KeyVoxLocalInference     1.0.5
  KeyVoxModels             1.0.0
  KeyVoxParakeet           1.1.1
  KeyVoxPredictiveKeyboard 1.1.0
  KeyVoxPromotions         1.2.0
  KeyVoxState              1.0.0
  KeyVoxStyleRewrite       1.2.0
  KeyVoxTTS                1.1.1
  KeyVoxTextComposition    1.1.0
  KeyVoxVibesAdapters      1.0.5
  KeyVoxVoiceActivity      1.1.1
  KeyVoxWhisper            1.2.1

---

## [1.6.4] - 2026-11-11

Makes spoken colons work after example phrases, improves suggestions typed before another word, and frees memory from closed keyboards.

### Added

- Added a message asking you to install the Shortcuts app when the KeyVox shortcut can't open on iOS 26 and newer.

### Fixed

- Fixed a spoken `colon` staying a word after phrases that introduce examples, such as `such as` or `for instance`.
- Fixed word suggestions for a word typed right before another word, so picking one replaces only the typed letters and keeps the next word.
- Fixed closed keyboards leaving their views behind in memory.
- Fixed the return-to-app and KeyVox Speak preparation text growing with larger text settings on most layouts, so it stays at the standard size everywhere.

### Package versions

KeyVox iOS 1.6.4
  KeyVoxCore               1.3.13
  KeyVoxEmoji              1.0.1
  KeyVoxKeyboardThemes     1.0.0
  KeyVoxLinguistics        1.0.2
  KeyVoxLocalInference     1.0.5
  KeyVoxModels             1.0.0
  KeyVoxParakeet           1.1.0
  KeyVoxPredictiveKeyboard 1.0.5
  KeyVoxPromotions         1.1.0
  KeyVoxState              1.0.0
  KeyVoxStyleRewrite       1.1.0
  KeyVoxTTS                1.1.0
  KeyVoxTextComposition    1.1.0
  KeyVoxVibesAdapters      1.0.5
  KeyVoxVoiceActivity      1.1.1
  KeyVoxWhisper            1.2.0

---

## [1.6.3] - 2026-11-07

Turns spoken periods, commas, and colons into punctuation, writes out casual words in Polished, and fixes crashes in the keyboard and Shortcut dictation.

### Added

- Added spoken periods and commas to dictation, so saying `period`, `full stop`, or `comma` types the mark, with the next sentence capitalized after a spoken period.
- Added spoken colons to dictation, including when `colon` is heard as the name `Colin`, while keeping real names in place.

### Changed

- Changed the Polished style to write out casual words such as `gonna`, `wanna`, and `gotta` in standard form.

### Fixed

- Fixed names and capital-only words losing their capitals after a spoken ellipsis.
- Fixed a keyboard crash that could happen while the keyboard was closing.
- Fixed a crash during Shortcut dictation when its Live Activity went away.

### Package versions

KeyVox iOS 1.6.3
  KeyVoxCore               1.3.11
  KeyVoxEmoji              1.0.1
  KeyVoxKeyboardThemes     1.0.0
  KeyVoxLinguistics        1.0.1
  KeyVoxLocalInference     1.0.5
  KeyVoxModels             1.0.0
  KeyVoxParakeet           1.1.0
  KeyVoxPredictiveKeyboard 1.0.4
  KeyVoxPromotions         1.1.0
  KeyVoxState              1.0.0
  KeyVoxStyleRewrite       1.1.0
  KeyVoxTTS                1.1.0
  KeyVoxTextComposition    1.1.0
  KeyVoxVibesAdapters      1.0.5
  KeyVoxVoiceActivity      1.1.1
  KeyVoxWhisper            1.2.0

---

## [1.6.2] - 2026-11-02

Keeps emoji on the keyboard's suggestion bar after the keyboard restarts, and stops dictation from joining words into a dictionary entry that was only partly spoken.

### Fixed

- Fixed the suggestion bar stopping its emoji after the keyboard restarted, until an emoji was typed again.
- Fixed dictation joining two spoken words into a dictionary entry when only the start of the entry was said.

### Package versions

KeyVox iOS 1.6.2
  KeyVoxCore               1.3.10
  KeyVoxEmoji              1.0.1
  KeyVoxKeyboardThemes     1.0.0
  KeyVoxLinguistics        1.0.0
  KeyVoxLocalInference     1.0.4
  KeyVoxModels             1.0.0
  KeyVoxParakeet           1.1.0
  KeyVoxPredictiveKeyboard 1.0.3
  KeyVoxPromotions         1.1.0
  KeyVoxState              1.0.0
  KeyVoxStyleRewrite       1.1.0
  KeyVoxTTS                1.1.0
  KeyVoxTextComposition    1.1.0
  KeyVoxVibesAdapters      1.0.4
  KeyVoxVoiceActivity      1.1.1
  KeyVoxWhisper            1.2.0

---

## [1.6.1] - 2026-10-29

Gives dictation and KeyVox Speak their own settings screens, makes keyboard suggestions and corrections smarter, and makes KeyVox Speak downloads safer.

### Added

- Added a Dictation screen in Settings for the dictation timeout, Live Activities, shortcut, dictation model, and microphone settings.
- Added a KeyVox Speak screen in Settings, above KeyVox Vibes, for the Speak timeout, engine, and voices.

### Changed

- Changed the default dictation timeout to 15 minutes, keeping any timeout already picked.
- Changed the download and delete prompts to stack their buttons, with the main action above Cancel.
- Changed KeyVox Speak engine and voice downloads to a fixed version, checking every file before it is installed.
- Changed the globe key on iPhone Duo to follow iOS, which now asks for it there in iOS 27.2.
- Hid the Keyboard Haptics toggle on iPad.

### Fixed

- Fixed the next-word bar showing fewer than three words while picking its words in a row.
- Fixed autocorrection missing words typed with two keys a key off.
- Fixed autocorrection replacing a real word with one that drops a letter that was tapped.

### Package versions

KeyVox iOS 1.6.1
  KeyVoxCore               1.3.9
  KeyVoxEmoji              1.0.0
  KeyVoxKeyboardThemes     1.0.0
  KeyVoxLinguistics        1.0.0
  KeyVoxLocalInference     1.0.4
  KeyVoxModels             1.0.0
  KeyVoxParakeet           1.1.0
  KeyVoxPredictiveKeyboard 1.0.3
  KeyVoxPromotions         1.1.0
  KeyVoxState              1.0.0
  KeyVoxStyleRewrite       1.1.0
  KeyVoxTTS                1.1.0
  KeyVoxTextComposition    1.1.0
  KeyVoxVibesAdapters      1.0.4
  KeyVoxVoiceActivity      1.1.1
  KeyVoxWhisper            1.2.0

---

## [1.6.0] - 2026-10-27

Runs KeyVox natively on iPad, and keeps the keyboard's delete key, letter case, and dictation waveform behaving as expected.

### Added

- Added native iPad support for the app, keyboard, share extension, and widget, in a single window and every orientation.
- Added a centered, readable layout for screens, onboarding buttons, and the keyboard tour on iPad.
- Added taller keyboard keys on iPad, with the landscape toolbar buttons kept shorter than the keys.

### Changed

- Changed dictation shortcut setup and KeyVox Speak on iPad to leave out the Action Button pages and copy, ending setup once the shortcut is added.
- Changed keyboard setup on iPad to return to a finished shortcut step.
- Changed the shortcut setup videos to fit within the page on iPad.
- Changed the KeyVox Speak and Vibes sheets to leave space under their buttons on iPad.
- Changed the KeyVox Speak privacy copy to say iPad on iPad.

### Fixed

- Fixed the dictation waveform freezing in the keyboard, including staying at idle after a start failure gave way to recording or transcribing.
- Fixed taps on the delete key typing a nearby letter in the middle of a word.
- Fixed the keyboard capitalizing every letter in fields that ask for all capitals; it now capitalizes only at the start of a sentence.
- Fixed attachments in a message keeping the keyboard from recognizing the start of a sentence.
- Fixed dictation formatting a list when the same word is spoken before every number, which left that word stuck to the end of each item.
- Fixed a spoken "number" before each list number staying in the list items.
- Fixed the Speak playback icons drifting off center in the keyboard.

### Package versions

KeyVox iOS 1.6.0
  KeyVoxCore               1.3.9
  KeyVoxEmoji              1.0.0
  KeyVoxKeyboardThemes     1.0.0
  KeyVoxLinguistics        1.0.0
  KeyVoxLocalInference     1.0.4
  KeyVoxModels             1.0.0
  KeyVoxParakeet           1.1.0
  KeyVoxPredictiveKeyboard 1.0.2
  KeyVoxPromotions         1.1.0
  KeyVoxState              1.0.0
  KeyVoxStyleRewrite       1.1.0
  KeyVoxTTS                1.1.0
  KeyVoxTextComposition    1.1.0
  KeyVoxVibesAdapters      1.0.4
  KeyVoxVoiceActivity      1.1.1
  KeyVoxWhisper            1.2.0

---

## [1.5.3] - 2026-10-25

Adds a Classic keyboard theme, makes better use of an open iPhone Duo, and lets dictation start while another app is using audio.

### Added

- Added a Classic Theme toggle in keyboard settings that gives the KeyVox keyboard neutral keys that follow the system keyboard in light and dark mode.
- Added a tip pointing to the Classic theme in keyboard settings.
- Added taller keys and more space between rows on an open iPhone Duo in landscape, whether partially or fully open.
- Added a side-by-side layout for the return-to-app and Speak preparation screens on an open iPhone Duo, with the text beside the video and the gap centered on the fold.

### Changed

- Disabled the Settings, Dictionary, and Speak keys until onboarding is complete.
- Changed the Speak key to always show, opening Speak setup when no voice is downloaded yet.
- Removed the blur behind toolbar keys so they tint the keyboard background like the other keys.

### Fixed

- Fixed dictation failing to start from the keyboard while another app was using audio; the keyboard now always hands off to KeyVox, which shows an error only when recording can't start.
- Fixed the first word after an opening quotation mark not being capitalized at the start of a sentence.
- Fixed dictionary entries replacing known words they aren't pronounced like, including plurals.
- Fixed the keyboard updating its contact and text replacement suggestions off the main thread.

### Package versions

KeyVox iOS 1.5.3
  KeyVoxCore               1.3.8
  KeyVoxEmoji              1.0.0
  KeyVoxKeyboardThemes     1.0.0
  KeyVoxLinguistics        1.0.0
  KeyVoxLocalInference     1.0.4
  KeyVoxModels             1.0.0
  KeyVoxParakeet           1.1.0
  KeyVoxPredictiveKeyboard 1.0.1
  KeyVoxPromotions         1.1.0
  KeyVoxState              1.0.0
  KeyVoxStyleRewrite       1.1.0
  KeyVoxTTS                1.1.0
  KeyVoxTextComposition    1.1.0
  KeyVoxVibesAdapters      1.0.4
  KeyVoxVoiceActivity      1.1.1
  KeyVoxWhisper            1.2.0

---

## [1.5.2] - 2026-10-23

Brings back the globe key for switching keyboards on iPhone Duo, and fits the return-to-app screens on shorter displays.

### Fixed

- Fixed the KeyVox keyboard on iPhone Duo having no globe key, which left no way to switch to another keyboard; the globe key now appears whenever another keyboard is turned on. This works around an iOS issue and will be removed once Apple fixes it.
- Fixed the return-to-app and playback preparation animations crowding the text around them on shorter displays; they now shrink to fit.

### Package versions

KeyVox iOS 1.5.2
  KeyVoxCore               1.3.7
  KeyVoxEmoji              1.0.0
  KeyVoxLinguistics        1.0.0
  KeyVoxLocalInference     1.0.4
  KeyVoxModels             1.0.0
  KeyVoxParakeet           1.1.0
  KeyVoxPredictiveKeyboard 1.0.0
  KeyVoxPromotions         1.1.0
  KeyVoxState              1.0.0
  KeyVoxStyleRewrite       1.1.0
  KeyVoxTTS                1.1.0
  KeyVoxTextComposition    1.1.0
  KeyVoxVibesAdapters      1.0.4
  KeyVoxVoiceActivity      1.1.1
  KeyVoxWhisper            1.2.0

---

## [1.5.1] - 2026-10-19

Keeps letters from disappearing after deleting a selected word with the KeyVox keyboard, and adds tips for the keyboard's settings and text replacements.

### Added

- Added tips pointing to the keyboard settings and to iOS text replacements, which work in the KeyVox keyboard.

### Fixed

- Fixed space and suggestion taps deleting the letter just typed after deleting a selected word.
- Fixed the space next to a deleted selected word so it is removed or kept as the text field's own smart delete would, including in email and URL fields.

### Package versions

KeyVox iOS 1.5.1
  KeyVoxCore               1.3.7
  KeyVoxEmoji              1.0.0
  KeyVoxLinguistics        1.0.0
  KeyVoxLocalInference     1.0.4
  KeyVoxModels             1.0.0
  KeyVoxParakeet           1.1.0
  KeyVoxPredictiveKeyboard 1.0.0
  KeyVoxPromotions         1.1.0
  KeyVoxState              1.0.0
  KeyVoxStyleRewrite       1.1.0
  KeyVoxTTS                1.1.0
  KeyVoxTextComposition    1.1.0
  KeyVoxVibesAdapters      1.0.4
  KeyVoxVoiceActivity      1.1.1
  KeyVoxWhisper            1.2.0

---

## [1.5.0] - 2026-10-18

Adds full letter keys with predictive typing and an emoji keyboard to the KeyVox keyboard, and loads dictation models without holding up app launch.

### Added

- Added letter keys to the KeyVox keyboard with autocorrection, word completions, next-word predictions, and sentence openers that learn from typing, using contacts, KeyVox Dictionary words and phrases, and text replacements as personal vocabulary.
- Added press-and-hold accents and symbols, key-up haptics, repeating delete, smart quotes, caps lock on a quick double shift tap, and landscape key sizing.
- Added an emoji keyboard with Frequently Used, categories, search by description, and skin tones, including separate tones for two-person emoji.
- Added up to three emoji suggestions for the word before the cursor in the suggestion bar.
- Added a Keyboard settings screen with Predictive Text, Emoji Keyboard, Open on 123, and Reset Learned Words.

### Changed

- The ABC key now opens the KeyVox letter keys; the globe key switches keyboards, and it now appears on iPhones with a Home button.
- Open on 123 opens the number page each time the keyboard opens or moves to a new field, and stays on letters after ABC is tapped.
- Dictation buttons, including Vibes, remain on the letter page until the last dictation is changed.
- Dictation models now load in the background instead of delaying app launch, and model installs finish with the model ready to use.

### Fixed

- Fixed sent messages and typing dropping frames while the KeyVox keyboard is showing by removing a per-key blur that did not change the keys' appearance.
- Fixed known words being merged into a custom-dictionary entry when their pronunciation does not match the entry, and fixed exact split spellings of multi-word entries not rejoining.
- Fixed the microphone staying in use after the dictation shortcut stops when no Live Activity is showing.
- Fixed the dictionary word editor's field spacing and the dictation shortcut tour showing neighboring pages or shifting on foldable-width iPhones.

### Package versions

KeyVox iOS 1.5.0
  KeyVoxCore               1.3.7
  KeyVoxEmoji              1.0.0
  KeyVoxLinguistics        1.0.0
  KeyVoxLocalInference     1.0.4
  KeyVoxModels             1.0.0
  KeyVoxParakeet           1.1.0
  KeyVoxPredictiveKeyboard 1.0.0
  KeyVoxPromotions         1.1.0
  KeyVoxState              1.0.0
  KeyVoxStyleRewrite       1.1.0
  KeyVoxTTS                1.1.0
  KeyVoxTextComposition    1.1.0
  KeyVoxVibesAdapters      1.0.4
  KeyVoxVoiceActivity      1.1.1
  KeyVoxWhisper            1.2.0

---

## [1.4.7] - 2026-10-06

Keeps the keyboard toolbar intact when the keyboard opens and prevents custom-dictionary matches from joining words across punctuation.

### Fixed

- Fixed keyboard toolbar buttons occasionally appearing as bare icons without their button backgrounds when the keyboard opens, in both full and compact keys.
- Fixed custom-dictionary matching joining words separated by sentence or clause punctuation into a dictionary entry while preserving exact matches across abbreviation periods.

### Package versions

KeyVox iOS 1.4.7
  KeyVoxCore            1.3.6
  KeyVoxLinguistics     1.0.0
  KeyVoxLocalInference  1.0.4
  KeyVoxModels          1.0.0
  KeyVoxParakeet        1.1.0
  KeyVoxPromotions      1.1.0
  KeyVoxState           1.0.0
  KeyVoxStyleRewrite    1.1.0
  KeyVoxTTS             1.1.0
  KeyVoxTextComposition 1.1.0
  KeyVoxVibesAdapters   1.0.4
  KeyVoxVoiceActivity   1.1.1
  KeyVoxWhisper         1.2.0

---

## [1.4.6] - 2026-09-27

Improves custom-dictionary accuracy, protects continuous speech in long dictations, and keeps shortcut-started Live Activities available through the recording session.

### Fixed

- Fixed recognized pronouns being replaced by unrelated single-word custom-dictionary entries while preserving exact dictionary matches.
- Fixed possessive suffixes being dropped when a split-word custom-dictionary match ends with a short word.
- Fixed unrelated neighboring words being combined into a custom-dictionary entry when the phonetic evidence is too weak.
- Fixed long dictations splitting continuous speech at a fallback chunk boundary when an earlier non-speech gap is available.
- Fixed a shortcut-started recording losing its required Live Activity when the Live Activities preference changes during the session; the activity now remains available until recording ends.

### Package versions

KeyVox iOS 1.4.6
  KeyVoxCore            1.3.5
  KeyVoxLinguistics     1.0.0
  KeyVoxLocalInference  1.0.4
  KeyVoxModels          1.0.0
  KeyVoxParakeet        1.1.0
  KeyVoxPromotions      1.1.0
  KeyVoxState           1.0.0
  KeyVoxStyleRewrite    1.1.0
  KeyVoxTTS             1.1.0
  KeyVoxTextComposition 1.1.0
  KeyVoxVibesAdapters   1.0.4
  KeyVoxVoiceActivity   1.1.1
  KeyVoxWhisper         1.2.0

---

## [1.4.5] - 2026-09-20

Preserves onboarding after protected-data launches, updates the Whisper runtime, and protects words beside exact custom-dictionary matches.

### Changed

- Updated the Apple Whisper runtime to upstream v1.9.4, including its timestamp parsing and runtime corrections while preserving existing app behavior and supported iOS versions.

### Fixed

- Fixed existing users being returned to onboarding when the app launches before protected data becomes available; KeyVox now waits for persisted state and restores onboarding progress without treating temporarily unreadable data as a fresh installation.
- Fixed exact single-token custom-dictionary matches consuming a neighboring word during split-word correction while preserving genuine split-word matches.

### Package versions

KeyVox iOS 1.4.5
  KeyVoxCore            1.3.4
  KeyVoxLinguistics     1.0.0
  KeyVoxLocalInference  1.0.4
  KeyVoxModels          1.0.0
  KeyVoxParakeet        1.1.0
  KeyVoxPromotions      1.1.0
  KeyVoxState           1.0.0
  KeyVoxStyleRewrite    1.1.0
  KeyVoxTTS             1.1.0
  KeyVoxTextComposition 1.1.0
  KeyVoxVibesAdapters   1.0.4
  KeyVoxVoiceActivity   1.1.1
  KeyVoxWhisper         1.2.0

---

## [1.4.4] - 2026-09-17

Keeps dictation changes attached to the current insertion, preserves keyboard access during required updates, and protects cloud dictionary data during restore recovery.

### Changed

- Kept keyboard dictation available when an app update is required while preserving the permanent update prompt in the containing app.

### Fixed

- Fixed Paragraph, List, and Vibe changes using output from a previous dictation when the current dictation's supporting data arrives late, while preserving the applied Vibe indicator until the matching data is available.
- Fixed restored timestamps without a local dictionary snapshot overwriting existing iCloud dictionary data; matching cloud snapshots are now accepted and persisted when local dictionary storage is missing.

### Package versions

KeyVox iOS 1.4.4
  KeyVoxCore            1.3.2
  KeyVoxLinguistics     1.0.0
  KeyVoxLocalInference  1.0.4
  KeyVoxModels          1.0.0
  KeyVoxParakeet        1.1.0
  KeyVoxPromotions      1.1.0
  KeyVoxState           1.0.0
  KeyVoxStyleRewrite    1.1.0
  KeyVoxTTS             1.1.0
  KeyVoxTextComposition 1.1.0
  KeyVoxVibesAdapters   1.0.4
  KeyVoxVoiceActivity   1.1.0
  KeyVoxWhisper         1.2.0

---

## [1.4.3] - 2026-09-15

Adds clearer keyboard feedback when dictation cannot start, improves language selection in Settings, and restores possessive matching for stylized dictionary entries.

### Added

- Added a temporary red X on the keyboard microphone control when dictation cannot start, with an accessible failure status and an automatic return to the ready state.

### Changed

- Changed language selection in Settings from a scrolling menu to the full-screen searchable picker, with Done in Settings while preserving Continue during onboarding.
- Changed navigation tab icons to yellow for better contrast.
- Updated keyboard dictation startup to detect unavailable audio before opening KeyVox and carry recorder startup failures back to the keyboard.
- Removed model-inserted ellipsis that happened during pauses in dictation.

### Fixed

- Fixed lowercase possessive near-misses of internally capitalized custom-dictionary entries failing to restore the saved spelling while preserving the possessive suffix.

### Package versions

KeyVox iOS 1.4.3
  KeyVoxCore            1.3.2
  KeyVoxLinguistics     1.0.0
  KeyVoxLocalInference  1.0.4
  KeyVoxModels          1.0.0
  KeyVoxParakeet        1.1.0
  KeyVoxPromotions      1.1.0
  KeyVoxState           1.0.0
  KeyVoxStyleRewrite    1.1.0
  KeyVoxTTS             1.1.0
  KeyVoxTextComposition 1.1.0
  KeyVoxVibesAdapters   1.0.4
  KeyVoxVoiceActivity   1.1.0
  KeyVoxWhisper         1.2.0

---

## [1.4.2] - 2026-09-13

Adds spoken ellipses, alphanumeric dictionary matching, and language-aware English analysis while updating iOS 27 audio handling and improving dictionary, list, number, money, and ellipsis behavior.

### Added

- Added `dot dot dot` support for dictation: three spoken `dot` tokens separated only by whitespace or punctuation now become a single Unicode ellipsis, and repeated literal-period ellipses are normalized to the same character.
- Added spoken-number matching for digit runs inside alphanumeric custom-dictionary entries, including entries with multiple numeric runs, while keeping each spoken number aligned with its original digits.
- Added language-aware linguistic analysis for dictation, Vibes, and Speak, with a bundled offline English fallback when Apple's analysis is incomplete; healthy Apple results remain preferred, dictation language now carries through post-processing and later keyboard or Vibes changes, and Speak uses its English model independently from the dictation-language setting.

### Changed

- Updated recording, Speak, cached replay, and voice previews to use iOS 27's asynchronous audio-session APIs, wait for unfinished handoffs, reuse compatible active sessions, and reject stale or duplicate playback work while retaining the existing path on earlier iOS versions.
- Updated Speak's recording-session and protected-data handling to preserve haptics and system sounds and avoid restoring foreground synthesis while the device remains locked.
- Changed the selected tab tint from indigo to yellow across supported tab-bar implementations.

### Fixed

- Fixed the Dictionary add button replaying or inheriting an interrupted entrance animation after leaving and returning to the tab.
- Fixed repeated `one` markers in separate paragraphs being converted into a numbered sequence; numbered-list formatting now requires consecutive spoken markers and preserves their original values.
- Fixed qualifying four-digit quantities before following words missing thousands separators when Apple linguistic evidence is unusable.
- Fixed Vibes losing major or minor currency words when linguistic lemmas are unavailable and mistaking an ambiguous dotted number for a time when a separate date or time immediately follows it.
- Fixed inline ellipses incorrectly capitalizing ordinary continuation words or disappearing during Vibes rewrites, while preserving intentional capitalization for `I`, acronyms, saved dictionary entries, internally capitalized terms, and new paragraphs.

---

## [1.4.1] - 2026-09-06

Keeps model downloads moving across app transitions and relaunches while improving download visibility, dictated capitalization, number and time preservation, and custom-dictionary accuracy.

### Added

- Added live Vibes AI download status, percentage, and progress to the Style tab card.
- Added live Speak model download and installation percentage to the Home tab card.

### Changed

- Updated Dictation, Speak, and Vibes AI model downloads to continue through foreground and background transitions, recover after relaunching the app, and retain progress without replacing an installed model until its new download is ready.
- Moved the Speak Timeout setting directly above the Speak download card so related controls stay together.

### Fixed

- Fixed interrupted or failed model downloads losing their recovery state, reporting stale progress, or hiding Speak installation failures before they could be resolved.
- Fixed dictation after numbered hyphen sequences beginning with lowercase text instead of preserving sentence-start capitalization.
- Fixed singular stylized dictionary entries being changed to possessives without suffix evidence and ordinary sentence-start capitalization being mistaken for stylized-word evidence.
- Fixed years in counterfactual phrases being reformatted as grouped quantities.
- Fixed Vibes rewrites leaving dotted times formatted like decimals while preserving actual version numbers, measurements, and percentages.
- Fixed warning icons on the Home tab aligning to the middle of wrapped warning text instead of its first line.

### Package versions

KeyVox iOS 1.4.1
  KeyVoxCore            1.2.8
  KeyVoxLocalInference  1.0.4
  KeyVoxParakeet        1.0.4
  KeyVoxPromotions      1.0.0
  KeyVoxStyleRewrite    1.0.13
  KeyVoxTTS             1.0.3
  KeyVoxTextComposition 1.0.4
  KeyVoxVibesAdapters   1.0.4
  KeyVoxVoiceActivity   1.0.0
  KeyVoxWhisper         1.1.0

---

## [1.4.0] - 2026-09-02

Adds Compact Keys, background dictation through Shortcuts and the Action Button, guided setup, and dynamic campaign cards while improving spoken numbers, list formatting, and dictionary accuracy.

### Added

- Added Compact Keys, a persisted two-row keyboard mode activated by long-pressing `#+=`, with a default-enabled Settings toggle and an explicit control for returning to the full layout.
- Added an installable Toggle KeyVox Dictation Shortcut that starts and stops dictation without opening KeyVox, keeps the active session visible through Live Activities, and returns completed text for pasting into any app.
- Added a guided Dictation Shortcut and Action Button setup flow for new and existing users, with instructional videos, direct Shortcut installation, reusable Settings guidance, and demonstrations of dictation and transcript handoff.
- Added dynamic campaign cards to the Home tab with platform- and version-aware content, campaign actions, sharing attribution, stable selection, and cached fallback content.
- Added KeyVox as a visible initial custom-dictionary entry on fresh installations so it can be edited or deleted like any other saved term.

### Changed

- Reordered onboarding so language selection, model and microphone preparation, Shortcut setup, keyboard enablement, and the keyboard tour follow the complete Dictate Anywhere setup path.
- Updated custom-dictionary hints and matching to use only user-visible saved entries instead of hidden built-in KeyVox product terms.

### Fixed

- Fixed PocketTTS pronunciation of grouped thousands, millions, billions, compact thousands, resolution-style uppercase `K` values, and decimal dollar-and-cent amounts.
- Fixed numbered-list detection so strong sequential marker patterns remain intact when list items contain unrelated numbers, while preserving safeguards for ambiguous sequences.
- Fixed multiword custom-dictionary matching so every changed word requires its own phonetic support, preventing a shared exact word from masking an unrelated replacement.
- Fixed Shortcut onboarding presentation conflicts with update prompts and other feature introductions while preserving progress, language navigation, and keyboard-tour completion state.
- Fixed initial KeyVox dictionary seeding so a failed first write is retried without restoring entries that an existing user deleted.

---

## [1.3.6] - 2026-08-23

Improves keyboard dictation around existing text while strengthening model selection, silence detection, number formatting, custom-dictionary matching, and factual money preservation in Vibes rewrites.

### Changed

- Updated Parakeet to use the same shared voice-activity detection as Whisper so captures without detected speech are rejected before decoding.
- Updated dictated number formatting to preserve and group complete spoken quantities through hundreds, thousands, and their remaining tens and units.
- Updated keyboard text composition to preserve contextual capitalization after colons, use locale-aware capitalization for calendar dates and standalone month names, and add missing spacing after hyphens or before following letters, numbers, and emoji.
- Updated custom-dictionary matching to require phonetic support for non-exact replacements while still correcting supported stylized near-misses before title-cased words.
- Updated Vibes rewrites to preserve complete mixed and grouped money amounts and remove unsupported currencies introduced by the local model.

### Fixed

- Fixed iOS retaining an unavailable active dictation model after it is removed or fails by immediately selecting another installed model while preserving selections that are still downloading or installing.
- Fixed model-added periods appearing before existing punctuation or lowercase continuation text, while preserving punctuation before quotation marks and correctly reusing or replacing adjacent question and exclamation marks.
- Fixed terminal periods being removed before content on a new line or an adjacent URL while retaining the expected behavior for ordinary lowercase continuations.
- Fixed dictated text running into following text in the host app when a required trailing space was missing.
- Fixed distinct mixed-case product names being replaced by unrelated custom-dictionary entries with similar coarse pronunciations.
- Fixed Vibes rewrites truncating, changing, splitting, or misformatting source-backed money facts.

---

## [1.3.5] - 2026-08-20

Keeps model downloads reliable when upstream repositories change.

### Changed

- Pinned Parakeet and Whisper downloads to verified artifact revisions so released app versions continue receiving the model files they expect.

### Fixed

- Fixed Parakeet installation failing after reaching 100% when upstream model metadata changes independently of the app.

---

## [1.3.4] - 2026-08-19

Adds language selection to iOS onboarding and improves accessible keyboard-tour layouts while fixing dictation spacing after selection deletion and custom-dictionary word endings.

### Added

- Added a searchable Whisper language picker before setup with Auto Detect and the complete supported-language catalog.
- Added persisted onboarding language selection with a route back from model and permission setup so the choice can be reviewed or changed.

### Changed

- Added extra spacing above the content on each main tab for a more comfortable default layout.
- Updated onboarding layouts, typography, scrolling, controls, and success presentation to remain usable across compact screens and larger Dynamic Type sizes.
- Updated the keyboard tour to keep its guidance and animation anchored inside the input card, prevent changes to the practice field before the KeyVox keyboard appears, and reserve the Finish action for the completed tour.
- Updated setup to activate Whisper after its model is ready while retaining the language selected during onboarding.
- Updated the Vibes introduction with clearer spacing above the logo and below the final writing example.
- Updated shared custom-dictionary matching through `KeyVoxCore` `1.2.5` to evaluate candidate-relative word endings more reliably while keeping scoring, thresholds, and single-token safety in separate responsibilities.

### Fixed

- Fixed keyboard dictation spacing after deleting selected text when iOS continues reporting a separator that was removed with the selection.
- Fixed onboarding language rows remaining interactive during the transition to setup, preventing the saved choice from changing after Continue is tapped.
- Fixed stylized custom-dictionary entries with plural and possessive endings so possessives require supporting context, plurals remain intact before verbs and conjunctions, and exact saved entries take precedence over shorter candidate-relative alternatives.

---

## [1.3.3] - 2026-08-15

Improves keyboard audio feedback, spoken punctuation, custom-dictionary accuracy, and navigation reliability.

### Changed

- Updated the keyboard listening indicator to react more quickly to speech, settle more naturally as input becomes quiet, and retain visible ripple movement between spoken phrases.
- Updated audio visualization to filter low-frequency background noise before driving the indicator without modifying captured dictation audio.
- Updated shared spoken punctuation handling through `KeyVoxCore` `1.2.4` so question-mark and exclamation-point commands work after more natural direct, adverbial, particle-led, and adjective-preposition clauses, including later sentences in a transcription.
- Updated the About settings help card to make the KeyVox Mac app easier to discover.

### Fixed

- Fixed a keyboard crash that could occur when leaving KeyVox for another keyboard while Caps Lock was enabled.
- Fixed spoken question-mark and exclamation-point commands so continuation text begins with the correct sentence capitalization.
- Fixed explicit questions that refer to punctuation noun phrases so wording such as `What's wrong with the question mark?` remains text instead of being converted into a punctuation command.
- Fixed stylized split-and-join custom-dictionary matching so an unrelated short tail cannot collapse an ordinary phrase such as `link the` into a saved entry such as `LinkTrak`.
- Fixed debug transcription traces so they remain available during normal app sessions while staying suppressed during automated checks.

---

## [1.3.2] - 2026-08-09

Improves custom-dictionary corrections, keyboard insertion around punctuation and symbols, and dictated time formatting.

### Changed

- Updated shared text composition through `KeyVoxTextComposition` `1.0.2` so sentence capitalization works consistently after punctuation and symbol delimiters, including when trailing whitespace is present.
- Updated custom-dictionary matching through `KeyVoxCore` `1.2.3` so joined stylized number words can resolve from both digit and fully spoken forms.

### Fixed

- Fixed joined custom-dictionary entries such as `EightyEight Pilots` and `OneHundredOne Dalmatians` so equivalent numeric and spoken dictation resolves to the saved styling.
- Fixed custom-dictionary possessives before adjective-and-noun phrases so dictation such as `cue boards latest update` becomes `Cueboard's latest update`.
- Fixed unrelated multiword pronunciation matches so ordinary phrases such as `Levin means` are not rewritten as possessive dictionary entries.
- Fixed keyboard capitalization at document and sentence boundaries when punctuation or symbol delimiters appear before the inserted dictation, while preserving lowercase continuation text after non-terminal delimiters.
- Fixed missing spacing after an existing ampersand during keyboard text insertion.
- Fixed dictated times with dotted meridiems before capitalized continuation text so `11 a.m. Eastern` becomes `11:00 AM Eastern` without an extra period.

### Package versions

KeyVox iOS 1.3.2
  KeyVoxCore            1.2.3
  KeyVoxLocalInference  1.0.4
  KeyVoxParakeet        1.0.4
  KeyVoxStyleRewrite    1.0.11
  KeyVoxTextComposition 1.0.2
  KeyVoxTTS             1.0.2
  KeyVoxVibesAdapters   1.0.4
  KeyVoxWhisper         1.1.0

---

## [1.3.1] - 2026-08-05

Adds numeric dictionary matching and emoji-aware text composition while improving speech-range handling, dictation responsiveness, and asynchronous lifecycle safety.

### Added

- Added numeric custom-dictionary matching for equivalent digit, cardinal, ordinal, and phonetic number forms, including joined and hyphenated entries.
- Added VAD-assisted speech-range trimming that removes trailing and inter-speech silence before Whisper decoding while preserving logical paragraph chunk boundaries.
- Added stylized mixed-case preservation and emoji-aware capitalization and spacing at document, sentence, line, and list boundaries through `KeyVoxCore` `1.2.2` and `KeyVoxTextComposition` `1.0.1`.

### Changed

- Updated shared transcription post-processing and deterministic variant generation to run on a serialized background queue, keeping no-speech completions isolated to `MainActor`.
- Updated iOS transcription lifecycle handling to await pipeline completion before applying transcription and session state changes, with per-recovery identity checks for canceled or superseded interrupted-capture recoveries.
- Updated keyboard diagnostics so raw transcription payloads are logged only in Debug builds when `KVX_DEBUG_LOG_RAW_TEXT=1` is explicitly enabled.

### Fixed

- Fixed numeric dictionary candidate evaluation so numeric source mappings remain aligned across variants, while singular/plural companion mismatches and unrelated plural or possessive tails are rejected.
- Fixed four-digit year normalization across qualified, coordinated, prepositional, clause-based, and extended-range references while continuing to group clear quantities and protecting nominal identifiers such as PIN numbers.
- Fixed longer dictation results so cleanup and deterministic variant generation no longer block UI work.
- Fixed asynchronous iOS dictation and interrupted-capture recovery results so canceled, superseded, or stale completions cannot overwrite newer transcription or session state.

### Package versions

KeyVox iOS 1.3.1
  KeyVoxCore            1.2.2
  KeyVoxLocalInference  1.0.4
  KeyVoxParakeet        1.0.4
  KeyVoxStyleRewrite    1.0.11
  KeyVoxTextComposition 1.0.1
  KeyVoxTTS             1.0.2
  KeyVoxVibesAdapters   1.0.4
  KeyVoxWhisper         1.1.0

---

## [1.3.0] - 2026-08-01

Adds selectable Whisper dictation languages and App Store review options, rejects noise-only captures before decoding, and improves shared transcript cleanup.

### Added

- Added a Language section to Dictation Model settings with Auto Detect and the complete set of languages supported by Whisper Base.
- Added device-local Whisper language persistence so each iPhone or iPad keeps its own selection, while missing or unsupported saved values safely return to Auto Detect.
- Added shared whole-capture voice-activity gating through `KeyVoxCore` `1.2.0` and `KeyVoxWhisper` `1.1.0`, using a bundled Silero `v5.1.2` model to identify recordings without speech before Whisper decoding.
- Added a Rate & Review card to Settings that opens the KeyVox App Store review page.
- Added an unobtrusive App Store review request for eligible established users after a recent successful dictation, limited to once per app version and deferred when onboarding, updates, dictation, playback, purchases, or another presentation is active.

### Changed

- Updated the iOS runtime to apply the selected Whisper language during model preparation and at the start of each transcription request so every capture uses one consistent language.
- Updated the Parakeet language section to remain on Auto Detect with guidance to its supported-language FAQ, without overwriting the saved Whisper selection.
- Updated iOS architecture documentation and the code map for language ownership, device-local persistence, the Whisper voice-activity gate, shared dictionary-matcher ownership, and the extracted Rate & Review settings section.

### Fixed

- Fixed steady background noise and other noise-only captures so they no longer reach Whisper decoding and produce hallucinated text, while recordings containing speech keep their complete original audio.
- Fixed compact dictated times such as `810 PM` so they normalize once to `8:10 PM` instead of becoming `8:10:00 PM`.
- Fixed strong spaced single-letter pronunciations so supported dictation such as individually spoken letters can match the intended custom dictionary term without weakening existing safeguards.
- Fixed unanchored plural split/join matches so unrelated phrases such as `main goes` do not collapse into stylized custom dictionary entries, while valid anchored replacements remain supported.
- Fixed stylized custom dictionary matching in guarded titlecase, list, noun, and particle contexts while preserving common-word protection and requiring eligible short-token evidence.
- Fixed acronym-bearing custom dictionary entries so pronunciation-supported dictation such as `chat GBT` can resolve to `ChatGPT` while unrelated wording such as `chat got` remains unchanged.
- Fixed exact three- and four-word custom dictionary phrases so the complete spoken phrase is replaced without leaving a duplicated prefix.
- Fixed multi-word custom dictionary matching around dotted domains so website text is not collapsed into an unrelated dictionary entry.
- Fixed normalized spoken email addresses so a sentence-ending period remains intact when the following sentence is initially captured as part of the domain.
- Fixed qualified year references such as `in 2012 maybe`, `in maybe 2015`, and `since at least 2012` so they remain years while similarly phrased quantities still receive thousands separators.
- Fixed incidental title casing at Whisper segment and audio-chunk boundaries while preserving proper names and capitalization after sentence-ending punctuation.
- Fixed the keyboard Vibes action when its model is unavailable so the containing app opens the correct model-recovery or trial experience.
- Fixed the keyboard toolbar layout after a call warning so the Vibes button returns without leaving stale spacing.

### Package versions

KeyVox iOS 1.3.0
  KeyVoxCore            1.2.1
  KeyVoxLocalInference  1.0.4
  KeyVoxParakeet        1.0.4
  KeyVoxStyleRewrite    1.0.11
  KeyVoxTextComposition 1.0.0
  KeyVoxTTS             1.0.2
  KeyVoxVibesAdapters   1.0.4
  KeyVoxWhisper         1.1.0

---

## [1.2.17] - 2026-07-27

Improves keyboard dictation around quotation marks, expands spoken terminal punctuation completion, and protects dictated text in debug diagnostics.

### Added

- Added shared capitalization and leading-spacing behavior through `KeyVoxTextComposition` `1.0.0`, including sentence-boundary, delimiter, and opening and closing quote awareness.

### Changed

- Updated keyboard text insertion to use the shared text-composition policy while keeping document-context collection, dictionary casing, and text insertion owned by the iOS keyboard.
- Updated keyboard insertion diagnostics to record normalization stage, change state, and text length without logging raw dictated text.
- Updated the iOS architecture documentation and code map for shared text-composition ownership and the new keyboard insertion coordinators.
- Updated `KeyVoxCore` to `1.1.1` with expanded spoken terminal punctuation completion for determiner-ending clauses.

### Fixed

- Fixed keyboard dictation immediately after an opening quote so the inserted text keeps sentence capitalization without an unwanted leading space.
- Fixed keyboard dictation after a closing quote so sentence continuations receive a leading space and lowercase default sentence casing, while terminal punctuation inside the quote starts a new sentence correctly.
- Fixed spoken terminal punctuation after determiner-ending phrases so clauses such as `I'm happy to hear that exclamation point` can end with the intended punctuation while ordinary punctuation-word references remain unchanged.

### Package versions

KeyVox iOS 1.2.17
  KeyVoxCore            1.1.1
  KeyVoxLocalInference  1.0.4
  KeyVoxParakeet        1.0.4
  KeyVoxStyleRewrite    1.0.11
  KeyVoxTextComposition 1.0.0
  KeyVoxTTS             1.0.2
  KeyVoxVibesAdapters   1.0.4
  KeyVoxWhisper         1.0.1

### Package changes

- `KeyVoxCore` `1.1.1` expands spoken terminal punctuation completion to eligible determiner-ending clauses while preserving punctuation-word references and protected short phrases.
- `KeyVoxTextComposition` `1.0.0` establishes the shared source of truth for leading capitalization and spacing across sentence starts, continuations, punctuation, delimiters, and quotation marks.

---

## [1.2.16] - 2026-07-19

Improves reversible List and Paragraph formatting consistency, preserves short trailing dictation audio, and strengthens custom dictionary matching.

### Changed

- Updated the keyboard's existing List and Paragraph long-press changes through `KeyVoxCore` `1.1.0` so deterministic state, saved and cached variant selection, paragraph collapse, ordered-list preservation, and post-Vibes layout adjustment use the same shared behavior across KeyVox clients.
- Updated the project README and iOS architecture documentation to explain keyboard tap versus long-press behavior and the shared ownership of reversible List and Paragraph formatting.
- Updated the bundled Whisper runtime through `KeyVoxWhisper` `1.0.1` from `whisper.cpp` `v1.7.5` to `v1.7.6`.

### Fixed

- Fixed Whisper dictation so trailing audio is still decoded when less than one second remains after the final completed segment.
- Fixed plural custom-dictionary matching so unrelated pronunciation collisions such as `checks` and `cues` are rejected while valid differently spelled homophones such as `queues` and `cues` remain supported.
- Fixed strong stylized dictionary corrections beside titlecase product wording so recognized text such as `Keybox Core` can still become `KeyVox Core` without weakening protection for unrelated name-like phrases.

### Package versions

KeyVox iOS 1.2.16
  KeyVoxCore           1.1.0
  KeyVoxLocalInference 1.0.4
  KeyVoxParakeet       1.0.4
  KeyVoxStyleRewrite   1.0.11
  KeyVoxTTS            1.0.2
  KeyVoxVibesAdapters  1.0.4
  KeyVoxWhisper        1.0.1

### Package changes

- `KeyVoxCore` `1.1.0` adds shared deterministic paragraph/list state, variant resolution, text shaping, and post-rewrite layout adjustment, rejects unrelated plural pronunciation collisions, and restores strong stylized matches beside titlecase product context.
- `KeyVoxWhisper` `1.0.1` updates the bundled `whisper.cpp` runtime to `v1.7.6` and adopts its 100-millisecond end-of-audio threshold so short trailing dictation audio is not skipped.

---

## [1.2.15] - 2026-07-15

Restores Neural Engine-backed background dictation on iOS 27, makes Parakeet model upgrades optional, completes ordinary dictated prose, and keeps long Vibes rewrites responsive.

### Added

- Added Apple's iOS 27 continued-processing inference entitlement so the existing Core ML speech-to-text path can use the Neural Engine while KeyVox is executing in the background.
- Added persistent dismissal for the optional Parakeet update prompt so choosing Later does not show the same prompt again while the update remains available in Settings.

### Changed

- Returned iOS 27 Whisper and Parakeet inference to their standard Neural Engine-capable runtimes instead of using the temporary CPU-only compatibility paths from the iOS 1.2.14 release branch.
- Returned `KeyVoxWhisper` to the upstream `whisper.cpp` v1.7.5 binary dependency and removed the temporary package-owned Whisper runtime artifact.
- Changed legacy Parakeet installations from a required iOS 27 migration to an optional update available to Parakeet users on iOS, while keeping complete legacy installations ready for dictation.
- Changed the Settings model card so a ready legacy Parakeet installation shows Update available and an Update action without being classified as failed or repair-required.
- Changed the keyboard model check so complete legacy and current Parakeet installations are both treated as ready; only incomplete or damaged installs surface the Settings repair action.
- Updated shared dictation cleanup through `KeyVoxCore` `1.0.20` so eligible multi-word prose receives a terminal period and terminal commas are replaced cleanly.
- Updated Vibes output repair through `KeyVoxStyleRewrite` `1.0.11` so long Casual and Polished dictations remain responsive while deterministic repair runs.

### Fixed

- Fixed iOS 27 background Whisper and Parakeet Neural Engine requests being canceled when the app had otherwise valid background execution time.
- Fixed legacy Parakeet install validation so required retained files and manifest SHA-256 entries are verified before an installation is accepted as ready.
- Fixed Parakeet decoder-state copying so padded or non-contiguous Core ML tensor layouts are validated against their addressable source and destination capacities before copying.
- Fixed ordinary dictated prose ending without sentence punctuation while preserving questions, exclamations, lists, labels, math, times, email addresses, and websites.
- Fixed long Vibes rewrites blocking overlay animation or spending unbounded work treating an entire paragraph as one possible number phrase.

### Package versions

KeyVox iOS 1.2.15
  KeyVoxCore           1.0.20
  KeyVoxLocalInference 1.0.4
  KeyVoxParakeet       1.0.4
  KeyVoxStyleRewrite   1.0.11
  KeyVoxTTS            1.0.2
  KeyVoxVibesAdapters  1.0.4
  KeyVoxWhisper        1.0.0

### Package changes

- `KeyVoxCore` `1.0.20` adds terminal-period completion for eligible prose, replaces terminal commas without producing duplicate punctuation, and preserves protected non-prose output.
- `KeyVoxParakeet` `1.0.4` keeps current and legacy model compatibility, restores CPU and Neural Engine execution on iOS 27, and validates padded encoder and decoder tensor storage before copying.
- `KeyVoxStyleRewrite` `1.0.11` moves deterministic output repair away from the main actor and bounds long-form number parsing while preserving supported factual repairs.
- `KeyVoxWhisper` `1.0.0` restores the upstream `whisper.cpp` v1.7.5 binary dependency now that iOS 27 background Neural Engine execution is enabled through the required app entitlement.

---

## [1.2.14] - 2026-07-11

Improves custom dictionary matching on the iOS 27 compatibility release branch so random recognizer titlecase is less likely to trigger accidental replacements.

### Changed

- Updated `KeyVoxCore` to `1.0.19` with dictionary matcher hardening for random Whisper titlecase output and shared post-transcription ownership of dictionary matching.

### Fixed

- Fixed custom dictionary matching so accidental titlecase output from Whisper does not replace ordinary words with weakly similar dictionary entries.
- Fixed common words so plain titlecase alone no longer counts as stylized dictionary evidence.
- Preserved supported structural-context dictionary corrections while requiring peer support for weak titlecase matches.
- Disabled Whisper dictionary prompt hinting so custom dictionary corrections are handled deterministically after transcription instead of being nudged upstream by prompt bias.

### Release origin

- This release entry was authored on the `ios-27-compat-release` branch for the iOS 27 Compatibility Release Branch and will be cherry-picked back to `main`.
- The underlying fixes are already present on `main`; this entry documents the iOS 1.2.14 compatibility-branch release packaging.

### Package versions

KeyVox iOS 1.2.14
  KeyVoxCore           1.0.19
  KeyVoxLocalInference 1.0.4
  KeyVoxParakeet       1.0.4
  KeyVoxStyleRewrite   1.0.10
  KeyVoxTTS            1.0.2
  KeyVoxVibesAdapters  1.0.4
  KeyVoxWhisper        1.0.1

### Package changes

- `KeyVoxCore` `1.0.19` hardens dictionary matching against random Whisper titlecase, requires corroboration before weak titlecase replacements, preserves structural-context corrections, and disables Whisper dictionary prompt hinting so dictionary corrections stay in shared post-transcription matching.

---

## [1.2.13] - 2026-07-05

Improves Vibes factual repair and shared dictation cleanup on the iOS 27 compatibility release branch so source-backed numbers, version strings, money amounts, punctuation, and known names survive local rewrite cleanup more reliably.

### Changed

- Updated `KeyVoxCore` to `1.0.18` with deterministic variant context support, refined spoken terminal punctuation guarding, and safer dictionary matching for known names.
- Updated `KeyVoxStyleRewrite` to `1.0.10` with stronger source-backed number, version, money, and deterministic variant repair for Vibes output.
- Updated iOS Vibes processing so the rewrite pipeline receives Core-owned deterministic dictation variants and can choose a no-list variant when it better preserves version-number evidence.

### Fixed

- Fixed Vibes rewrites so version-number dictation such as spoken dot or point-separated versions can recover the intended numeric form instead of staying as a list or mixed spoken/numeric output.
- Fixed Vibes money repair so decimal amounts such as five point three dollars remain `$5.3` instead of being repaired down to the minor digit.
- Fixed Vibes number repair so trailing spoken values, spoken `oh` digit sequences, connector-based hundreds, and nearby separate numeric facts are preserved from source evidence.
- Fixed dictionary matching so longer known names are not replaced by shorter stylized dictionary entries on weak evidence.
- Fixed spoken terminal punctuation cleanup so punctuation-word references stay protected while eligible short terminal commands can still convert to punctuation symbols.

### Release origin

- This release entry was authored on the `ios-27-compat-release` branch for the iOS 27 Compatibility Release Branch and will be cherry-picked back to `main`.
- The underlying fixes are already present on `main`; this entry documents the iOS 1.2.13 compatibility-branch release packaging.

### Package versions

KeyVox iOS 1.2.13
  KeyVoxCore           1.0.18
  KeyVoxLocalInference 1.0.4
  KeyVoxParakeet       1.0.4
  KeyVoxStyleRewrite   1.0.10
  KeyVoxTTS            1.0.2
  KeyVoxVibesAdapters  1.0.4
  KeyVoxWhisper        1.0.1

### Package changes

- `KeyVoxCore` `1.0.18` adds deterministic variant context APIs for Vibes, refines spoken terminal punctuation reference guards, and protects known titlecase names from weak stylized dictionary matches.
- `KeyVoxStyleRewrite` `1.0.10` adds deterministic repair for trailing number evidence, spoken zero digit evidence, version separators, decimal money amounts, nearby numeric facts, and connector-based hundreds, while splitting number evidence repair into focused files.

---

## [1.2.12] - 2026-06-28

Fixes Vibes decimal rewrites so source-backed values such as `5.5`, `GPT-5.6`, and `5.05` survive Casual and Polished model cleanup.

### Fixed

- Fixed Vibes decimal rewrite repair through `KeyVoxStyleRewrite` `1.0.9` so source-backed spoken decimals such as five point five are preserved when Casual or Polished rewrites drift to outputs like `10`, `5`, `5 point 5`, or `5 points 5`.
- Fixed fused Vibes decimal outputs such as `GPT56` so iOS rewrite repair restores deterministic output like `GPT-5.6`.
- Preserved source fractional width for decimal evidence such as `5.05` so rewritten output does not collapse it to `5.5`.

### Release origin

- This release entry was released from the `ios-27-compat-release` branch, the iOS 27 Compatibility Release Branch, before being cherry-picked elsewhere.

### Package versions

KeyVox iOS 1.2.12
  KeyVoxCore           1.0.17
  KeyVoxLocalInference 1.0.4
  KeyVoxParakeet       1.0.4
  KeyVoxStyleRewrite   1.0.9
  KeyVoxTTS            1.0.2
  KeyVoxVibesAdapters  1.0.4
  KeyVoxWhisper        1.0.1

### Package changes

- `KeyVoxStyleRewrite` `1.0.9` adds deterministic decimal evidence preservation for Vibes rewrites, including changed, truncated, pluralized, fused, boundary, and fractional-width decimal repair cases.

---

## [1.2.11] - 2026-06-11

Restores dictation behavior on iOS 27 beta while adding a safer Parakeet model update path.

### Added

- Added a required Parakeet model update prompt for iOS 27 devices with legacy Parakeet artifacts, including a direct path into the Settings dictation model card.
- Added model-card update states so required artifact updates show an Update action while ordinary incomplete installs still show Repair.
- Added keyboard-side dictation model status checks so the keyboard can distinguish missing models from models that need to be updated or repaired.
- Added a local `KeyVoxWhisper` runtime artifact so iOS 27 can use a KeyVox-owned Whisper Core ML compatibility path.

### Changed

- Updated fresh Parakeet installs to download the current FluidInference v3 artifact layout with `EncoderInt4.mlmodelc` and `JointDecisionv3.mlmodelc`, reducing the estimated Parakeet download size shown in Settings to about 335 MB.
- Updated Parakeet validation so existing legacy Parakeet installs remain usable on iOS 26 and below, while iOS 27 requires the current artifact set before Parakeet dictation can continue.
- Updated Parakeet repair/update behavior so model updates stage new artifacts before replacing the installed model, preserving the selected dictation provider during updates while keeping delete behavior separate.
- Updated Settings scrolling so required model update prompts can open and scroll to the dictation model card.
- Updated Live Activity attributes for Swift concurrency compatibility.

### Fixed

- Fixed Whisper dictation on iOS 27 by routing the Whisper Core ML encoder away from the failing ANE path on iOS 27 and newer while keeping earlier OS behavior unchanged.
- Fixed Parakeet dictation on iOS 27 by supporting the current Parakeet v3 artifact layout and routing the updated encoder, decoder, and joint Core ML execution through the iOS 27 compatibility path.
- Fixed current Parakeet artifacts on iOS 26 and below by handling padded encoder output strides without changing the legacy Parakeet artifact path.
- Fixed legacy Parakeet installs on iOS 26 and below so they do not get incorrectly marked as needing repair or update.
- Fixed active dictation provider fallback so an in-progress update of the selected model does not switch the user back to another installed model.
- Fixed keyboard model warnings so repair/update-required models no longer appear as a generic “Install a dictation model” state.
- Fixed duplicate dictation provider warmup on launch.

### Package versions

KeyVox iOS 1.2.11
  KeyVoxCore           1.0.17
  KeyVoxLocalInference 1.0.4
  KeyVoxParakeet       1.0.4
  KeyVoxStyleRewrite   1.0.7
  KeyVoxTTS            1.0.2
  KeyVoxVibesAdapters  1.0.4
  KeyVoxWhisper        1.0.1

### Package changes

- `KeyVoxWhisper` `1.0.1` adds a package-owned local `whisper.cpp` runtime artifact and routes the Whisper Core ML encoder through a CPU-only policy on iOS 27 and newer to avoid the iOS 27 beta ANE failure path.
- `KeyVoxParakeet` `1.0.4` supports the current FluidInference Parakeet v3 artifact layout, keeps legacy artifact loading for existing installs, routes updated Parakeet Core ML execution through the iOS 27 compatibility path, and handles padded encoder output strides for the current artifacts on iOS 26 and below.

---

## [1.2.10] - 2026-06-06

Improves Vibes money preservation, refreshes the Polished adapter, and refines shared terminal punctuation cleanup.

### Changed

- Updated the bundled Polished Vibes adapter through `KeyVoxVibesAdapters` `1.0.4` so Polished resolves to `polished-alpha-027-lora.gguf`, refreshed for bad-rating meaning preservation.
- Updated Polished adapter validation through `KeyVoxLocalInference` `1.0.4` with AP-style small-number expectations and clearer live prompt progress logging.
- Updated iOS local Vibes logging and documentation so adapter references come from the shared adapter catalog and name the current Polished adapter.

### Fixed

- Fixed Vibes money output repair through `KeyVoxStyleRewrite` `1.0.7` so rewritten currency values can be restored from source evidence when multi-money amounts drift.
- Fixed Vibes money preservation for comma-grouped source amounts and chunked spoken money phrases such as five thousand twenty two dollars.
- Refined shared terminal punctuation cleanup through `KeyVoxCore` `1.0.17` so the short leading reference guard uses the exact two-token context it protects.

### Package versions

KeyVox iOS 1.2.10
  KeyVoxCore           1.0.17
  KeyVoxLocalInference 1.0.4
  KeyVoxParakeet       1.0.3
  KeyVoxStyleRewrite   1.0.7
  KeyVoxTTS            1.0.2
  KeyVoxVibesAdapters  1.0.4
  KeyVoxWhisper        1.0.0

### Package changes

- `KeyVoxCore` `1.0.17` refines the terminal spoken punctuation boundary guard used by shared dictation cleanup.
- `KeyVoxStyleRewrite` `1.0.7` repairs multi-money amount drift, preserves comma-grouped source money amounts, parses chunked spoken number phrases for money evidence, and tightens currency-adjacent number repair for Vibes rewrites.
- `KeyVoxLocalInference` `1.0.4` updates Polished live validation expectations for the promoted alpha-027 adapter.
- `KeyVoxVibesAdapters` `1.0.4` promotes the bundled Polished adapter resource to `polished-alpha-027-lora.gguf`.

---

## [1.2.9] - 2026-06-02

Improves keyboard cursor trackpad movement and adds shared terminal punctuation handling for dictation and Vibes rewrites.

### Added

- Added velocity-aware spacebar trackpad cursor movement so slow horizontal drags stay precise while faster drags can move the insertion point farther per gesture step.
- Added timestamped spacebar trackpad movement events so cursor acceleration is based on measured gesture velocity instead of raw movement distance alone.
- Added shared dictation cleanup for spoken terminal punctuation commands so sentence-ending `question mark`, `exclamation point`, and `exclamation mark` can become `?` and `!`.
- Added shared support for repeated and mixed terminal punctuation command sequences, including doubled punctuation and mixed `?!` or `!?` ordering.
- Added deterministic Vibes output repair for terminal punctuation boundaries so rewritten output can preserve source-backed `!`, `?`, `?!`, and `!?` endings.

### Changed

- Updated keyboard cursor trackpad configuration with explicit minimum and maximum cursor velocity multipliers, acceleration velocity bounds, and a sampling floor for stable gesture timing.
- Updated shared transcription post-processing so spoken terminal punctuation normalization runs before terminal time punctuation and caps handling.
- Updated Vibes output repair so terminal punctuation restoration is routed through the shared repair path used by Casual, Polished, and Chill.
- Updated Chill rewrite formatting so output repair is reapplied after heuristic cleanup, preserving proven terminal punctuation after lowercase formatting.
- Updated iOS engineering and codemap documentation for the terminal punctuation behavior shared through `KeyVoxCore` and `KeyVoxStyleRewrite`.

### Fixed

- Fixed spacebar trackpad cursor movement feeling too uniform by keeping deliberate drags precise and accelerating fast horizontal movement.
- Fixed dictated sentence endings where spoken `question mark`, `exclamation point`, or `exclamation mark` could remain as words instead of terminal punctuation.
- Fixed punctuation-wrapped spoken terminal commands so surrounding punctuation does not block the intended terminal symbol.
- Fixed ordinary references to punctuation wording so ambiguous phrases are left unchanged when token context does not indicate a sentence-ending command.
- Fixed Vibes rewrites so model changes, dropped punctuation, simplified punctuation, or question/exclamation drift do not lose source-backed terminal punctuation.
- Fixed terminal punctuation repair across paragraph boundaries so restored punctuation does not collapse rewritten paragraph breaks into a single space.

### Package versions

KeyVox iOS 1.2.9
  KeyVoxCore           1.0.16
  KeyVoxLocalInference 1.0.3
  KeyVoxParakeet       1.0.3
  KeyVoxStyleRewrite   1.0.6
  KeyVoxTTS            1.0.2
  KeyVoxVibesAdapters  1.0.3
  KeyVoxWhisper        1.0.0

### Package changes

- `KeyVoxCore` `1.0.16` adds linguistic-token-based spoken terminal punctuation normalization for shared dictation cleanup, including repeated command sequences, punctuation-wrapped commands, clause-ending commands, and false-positive protection for ordinary punctuation references.
- `KeyVoxStyleRewrite` `1.0.6` adds deterministic terminal punctuation boundary repair for Vibes rewrite output, including exclamation restoration, mixed terminal punctuation restoration, model drift from `!` to `?`, Chill preservation, and paragraph-break preservation.

---

## [1.2.8] - 2026-06-01

Fixes duplicate keyboard dictation insertion and improves text normalization for reaction tokens, PocketTTS symbols, negative numbers, and hyphenated text.

### Fixed

- Fixed keyboard dictation so a late transcription-ready callback is ignored after reconciliation has already returned dictation to idle.
- Fixed PocketTTS so `/`, `\`, `+`, and `=` are spoken as words instead of being dropped during text normalization.
- Fixed PocketTTS so attached negative numbers such as `-5`, `-42`, and `-3.14` are spoken as negative values.
- Fixed PocketTTS so contextual hyphens are preserved in words, subtraction expressions, ISO-style dates, phone-number-like values, and numeric ranges.
- Fixed dictation cleanup so uppercase reaction tokens `LOL`, `LMAO`, `LMFAO`, `OMG`, and `WTF` normalize to lowercase forms before final sentence casing.

### Package versions

KeyVox iOS 1.2.8
  KeyVoxCore           1.0.15
  KeyVoxLocalInference 1.0.3
  KeyVoxParakeet       1.0.3
  KeyVoxStyleRewrite   1.0.5
  KeyVoxTTS            1.0.2
  KeyVoxVibesAdapters  1.0.3
  KeyVoxWhisper        1.0.0

---

## [1.2.7] - 2026-05-30

Refreshes the return-to-host animation assets, tightens the Speak return message, and aligns the keyboard logo bar with the Vibes control.

### Changed

- Updated the ReturnToHost video and placeholder assets so the first frame matches the refreshed animation.
- Updated the Speak ready-to-return message so users know they can listen in the original app.
- Updated the keyboard logo bar portrait alignment so it anchors to the Vibes control.
- Updated the minimum supported iOS app version to 1.2.6.

### Package versions

KeyVox iOS 1.2.7
  KeyVoxCore           1.0.14
  KeyVoxLocalInference 1.0.3
  KeyVoxParakeet       1.0.3
  KeyVoxStyleRewrite   1.0.5
  KeyVoxTTS            1.0.1
  KeyVoxVibesAdapters  1.0.3
  KeyVoxWhisper        1.0.0

---

## [1.2.6] Build 3 - 2026-05-30

Fixes Paragraphs and Lists tap behavior for untouched dictation and improves Whisper recovery for trailing words.

### Fixed

- Fixed Paragraphs and Lists taps so untouched, untransformed dictation no longer prevents changing the stored default settings.
- Fixed transformed-dictation protection so only the key that created the active Paragraphs or Lists transform is blocked from changing its default setting.
- Fixed Whisper transcription recovery so long captures can keep trailing words that were left out of the first decode.
- Fixed recording startup so KeyVox retries instead of crashing when iOS has not finished preparing the microphone input.

### Package versions

KeyVox iOS 1.2.6
  KeyVoxCore           1.0.14
  KeyVoxLocalInference 1.0.3
  KeyVoxParakeet       1.0.3
  KeyVoxStyleRewrite   1.0.5
  KeyVoxTTS            1.0.1
  KeyVoxVibesAdapters  1.0.3
  KeyVoxWhisper        1.0.0

---

## [1.2.5] Build 3 - 2026-05-29

Adds reversible long-press formatting for the latest untouched dictation, including audio-derived paragraphs, deterministic lists, and Caps Lock reversal.

### Added

- Added audio-derived paragraph and inline variants from Whisper and Parakeet so Paragraphs can be applied later from captured audio boundary evidence instead of guessed from visible text.
- Added deterministic paragraph/list variants for every base dictation state so the keyboard can swap Paragraphs and Lists on the latest untouched insertion without rerunning transcription.
- Added selected pre-Caps text to latest dictation artifacts so Caps Lock can be reversed after Vibes or base dictation output has already been inserted.
- Added Caps Lock long-press support for applying or removing uppercase formatting on the latest untouched dictation.

### Changed

- Updated keyboard long-press formatting so Paragraphs, Lists, Vibes, and Caps Lock behave as reversible state controls for the latest untouched KeyVox insertion.
- Updated Vibes replacement caching to reuse rendered style output for the current paragraph/list state instead of reprocessing already-rendered combinations.
- Updated deterministic list variants to honor the configured list render mode, including preserving multiline list separation when converting from no-list to list.
- Updated Paragraphs and Lists tap handling so accidental taps during an active untouched insertion do not silently change the stored default setting.
- Updated Caps Lock visual state so active dictation casing uses the same light and dark active color pattern as the other formatting controls.
- Split the keyboard latest-insertion dictation-change controller into focused files grouped under `DictationChange`.
- Updated iOS engineering and codemap documentation for latest-artifact state, pre-Caps selected text, deterministic long-press controls, and Caps Lock reversal.

### Fixed

- Fixed Paragraphs and Lists indicators so they reflect the formatting actually applied to the current untouched insertion instead of lighting from unrelated deterministic variants.
- Fixed paragraph/list no-op handling so long press does not show processing feedback when the stored variant would not change the text.
- Fixed Vibes reapply after list/paragraph changes so cached rendered variants are preserved across deterministic state changes.
- Fixed list reapply after Vibes changes so multiline list structure keeps the proper separation before the first list marker.
- Fixed Caps Lock reversal for dictated text inserted while Caps Lock and a Vibe are active.
- Fixed Caps Lock display state so changing Paragraphs, Lists, or Vibes while Caps is active preserves the reversible uppercase layer.
- Fixed Caps Lock long-press visuals so yellow means an active reversible transform while the filled icon and pressed state follow the transformed casing.

### Package versions

KeyVox iOS 1.2.5
  KeyVoxCore           1.0.13
  KeyVoxLocalInference 1.0.3
  KeyVoxParakeet       1.0.3
  KeyVoxStyleRewrite   1.0.5
  KeyVoxTTS            1.0.1
  KeyVoxVibesAdapters  1.0.3
  KeyVoxWhisper        1.0.0

---

## [1.2.4] - 2026-05-24

Extends the Vibes trial, refreshes Vibes trial copy, and strengthens deterministic numeric repair for local rewrite output.

### Added

- Added a shared Vibes trial duration policy so the containing app, keyboard extension, UI copy, and tests read the same local trial length.
- Added a 3-day Vibes trial with a versioned trial-start defaults key so users get the refreshed trial window without resetting intro, unlock, model, or selected-Vibe state.
- Added shared Vibes trial remaining-time formatting with adaptive day, hour, and minute output.
- Added dictation-provider-aware Vibes example text so the Style tab and Vibes intro can show examples that match the active Whisper or Parakeet dictation model.
- Added an English-only language support disclosure to the Vibes usage intro scene.
- Added a Settings help card that opens the KeyVox FAQ and contact page with campaign tracking.
- Added shared factual number evidence repair through `KeyVoxStyleRewrite` `1.0.2` for changed, deleted, and separator-drifted numeric values in rewritten text.
- Added Vibes output repair support for preserving spoken-number list cues when local rewrites flatten raw dictated list markers.
- Added deterministic time-versus-decimal separator repair so source evidence can preserve values such as `5:30` and `5.30` correctly after local model rewriting.

### Changed

- Updated Vibes intro, unlock, and Style tab copy around trials, unlock prompts, active-trial status, and missing-model download guidance.
- Updated the Vibes info sheet to keep a bottom `Vibe Now` CTA for already-unlocked users.
- Updated the Speak intro sheet so its primary action advances through intro scenes and only offers `Speak Now` or `Try Now` on the final relevant scene.
- Moved the Vibes English-only disclosure from the examples intro scene to the usage intro scene, matching the Speak disclosure placement and styling.
- Updated the GitHub support card in Settings so only the `Open` action button launches GitHub Sponsors.
- Updated the keyboard Vibes trial gate to use the shared trial duration policy instead of a separate extension-side duration constant.
- Extracted keyboard paragraph/list deterministic formatting into a focused formatter so latest-insertion session handling stays separate from text-shaping rules.
- Shared keyboard long-press processing indicator and haptic handling across Vibes, Paragraphs, and Lists changes.
- Updated money fact repair to parse multi-token spoken number phrases through the shared number evidence path before applying currency-specific repair.
- Updated Chill formatting so colon-separated numeric runs collapse consistently with its relaxed punctuation policy.
- Updated iOS engineering and codemap documentation for the Vibes trial policy, trial time formatter, expanded style rewrite output repair ownership, and keyboard deterministic formatting split.

### Fixed

- Fixed Vibes trial state so the refreshed 3-day trial uses a new versioned trial-start key without clearing unrelated Vibes state.
- Fixed Vibes trial remaining-time copy so active trials can display days and hours instead of only hour/minute text.
- Fixed the Style tab `Try Now` action so explicitly requested Vibes sheets can present immediately after onboarding while automatic intro deferral still waits for the next eligible launch.
- Fixed the Speak intro so first-time users are guided through the scenes before the final setup or start action instead of seeing the same primary action on every scene.
- Fixed Vibes examples so Parakeet users see spoken-number-oriented examples instead of Whisper-style numeric punctuation examples.
- Fixed Vibes rewrites so decimal and time separators are less likely to drift when rewritten output changes punctuation around numeric evidence.
- Fixed Vibes rewrites so factual numeric values are restored more consistently when the local model changes or deletes number evidence between otherwise aligned source words.
- Fixed Vibes rewrites so ambiguous non-numeric source phrases are restored when the local model inserts unsupported factual number evidence.
- Fixed Vibes rewrites so decimal money amounts do not keep duplicate minor currency words when the local model formats dollars and cents.
- Fixed Vibes rewrites so spoken list cues can be restored while preserving cue punctuation and avoiding ordered-list marker AP-style regressions.
- Fixed keyboard Paragraphs and Lists toggle display so it reflects the active untouched insertion state and returns to the stored settings state when the insertion is edited or selection changes.
- Fixed keyboard paragraph/list long-press changes so processing haptics fire consistently and numbered list structure is preserved when paragraph formatting is reverted.

### Package versions

KeyVox iOS 1.2.4
  KeyVoxCore           1.0.12
  KeyVoxLocalInference 1.0.3
  KeyVoxParakeet       1.0.3
  KeyVoxStyleRewrite   1.0.2
  KeyVoxTTS            1.0.1
  KeyVoxVibesAdapters  1.0.3
  KeyVoxWhisper        1.0.0

## [1.2.3] - 2026-05-22

Improves Vibes factual-number preservation, refreshes bundled Polished and Casual adapters, and fixes the keyboard Vibes key after an edited dictation.

### Added

- Added deterministic Vibes output repair for address numbers, ordinal street contexts, deleted low-number evidence, money amounts, currency operands, and AP-style low-number cleanup.
- Added focused Vibes output repair modules for punctuation, AP-style numbers, address facts, deleted number evidence, money facts, and shared repair support.
- Added live local-model coverage for address-shaped inputs, money and time boundaries, ordinal streets, math operands, AP-style repair behavior, and deleted-number repair behavior.
- Added continuation training materials for Casual alpha-6, alpha-7, alpha-8, and alpha-9 plus Polished alpha-026 to strengthen money, address, time, spoken-year, and rating-formatting boundaries.

### Changed

- Updated the bundled Polished Vibes adapter to `polished-alpha-026-lora.gguf`.
- Updated the bundled Casual Vibes adapter to `casual-alpha-9-lora.gguf`.
- Updated the adapter catalog so Polished and Casual resolve to the refreshed bundled Vibes adapter resources.
- Moved rating-formatting behavior away from adapter-specific expectations and into deterministic AP-style number repair.
- Removed the second dictionary normalization pass after Vibes style output transformation so dictionary correction remains owned by base dictation post-processing.
- Updated Vibes training documentation and iOS engineering documentation for the refreshed adapter and output repair behavior.

### Fixed

- Fixed Vibes rewrites so source address numbers stay factual when local rewrite output collapses digits, turns addresses into time-shaped text, or drifts around ordinal street wording.
- Fixed Vibes rewrites so money amounts, split dollar-and-cent phrases, and numeric currency operands are restored when source dictation contains clear currency evidence.
- Fixed Vibes rewrites so removed low-number words can be restored when the surrounding rewritten text still aligns with the source evidence.
- Fixed shared dictation cleanup so address numbers such as `1152 North Washington Street` are protected from thousands grouping while nearby ordinary quantities can still receive separators.
- Fixed the iOS keyboard Vibes key so, after the latest dictation has been edited or otherwise no longer matches the untouched insertion, the key shows the selected next Vibe instead of the stale Vibe from the previous transform.

### Package versions

KeyVox iOS 1.2.3
  KeyVoxCore           1.0.12
  KeyVoxLocalInference 1.0.3
  KeyVoxParakeet       1.0.3
  KeyVoxStyleRewrite   1.0.1
  KeyVoxTTS            1.0.1
  KeyVoxVibesAdapters  1.0.3
  KeyVoxWhisper        1.0.0

## [1.2.2] - 2026-05-20

Fixes Vibes rewrite memory cleanup after dictation, refreshes bundled Vibes adapters for money-boundary recognition, and improves shared dictionary matching for stylized product phrases.

### Fixed

- Released warmed Vibes rewrite resources after dictation finishes, is cancelled, becomes stale, has no captured audio, or cannot continue because the dictation model is unavailable.
- Cancelled pending Vibes rewrite prewarm work before unloading local rewrite resources so the app does not keep the local model resident after a dictation session no longer needs it.
- Updated the bundled Casual Vibes adapter to alpha-5 so adjacent money and quantity phrases stay separated in dollar amounts followed by day counts, price ratios, star rating counts, and math expressions with money operands.
- Updated the bundled Polished Vibes adapter to alpha-025 so adjacent money and quantity phrases stay separated while preserving the teen-number age-compound fix from the 1.2.1 line.
- Added live local-model guard coverage for Polished and Casual money-boundary behavior.
- Fixed shared dictionary matching so two-token stylized entries such as `KeyVox Speak` can recover leading-token near misses like `Kivok Speak` through the normal dictionary matcher path.
- Removed built-in KeyVox alias variants so the package-owned entries use the same canonical dictionary matching path as user dictionary entries.
- Reapplied shared dictionary normalization after Vibes output transformation so transformed text can still be corrected before casing and paste.

### Package versions

KeyVox iOS 1.2.2 (build 1)
  KeyVoxCore           1.0.11
  KeyVoxLocalInference 1.0.2
  KeyVoxParakeet       1.0.3
  KeyVoxStyleRewrite   1.0.0
  KeyVoxTTS            1.0.1
  KeyVoxVibesAdapters  1.0.2
  KeyVoxWhisper        1.0.0

## [1.2.1] - 2026-05-18

Fixes a keyboard extension crash path by rasterizing the Vibes key logo before display, improves Vibes spoken year and age-compound recognition, and preserves spoken year formatting during shared dictation cleanup.

### Fixed

- Fixed a keyboard extension crash that could prevent affected users from opening the KeyVox keyboard from the globe key when the Vibes logo rendered through live template-vector tinting.
- Updated the Vibes key none-state logo to render as a cached tinted bitmap before assignment while preserving the existing Vibes key layout, state colors, and behavior.
- Updated bundled Casual and Polished Vibes adapters so spoken year references are preserved more reliably during local rewrite.
- Updated the bundled Polished Vibes adapter to alpha-024 so teen-number age compounds such as `eighteen year old` become `18-year-old` instead of `8-year-old`.
- Added Polished Vibes guard coverage for `8-year-old` versus `18-year-old`, `$180` versus `$1,800`, adjacent teen age compounds, and the full 2010s spoken-year sweep.
- Fixed shared dictation cleanup so spoken year references stay ungrouped while nearby spoken quantities can still receive thousands separators.

### Package versions

KeyVox iOS 1.2.1 (build 5)
  KeyVoxCore           1.0.10
  KeyVoxLocalInference 1.0.1
  KeyVoxParakeet       1.0.3
  KeyVoxStyleRewrite   1.0.0
  KeyVoxTTS            1.0.1
  KeyVoxVibesAdapters  1.0.1
  KeyVoxWhisper        1.0.0

## [1.2.0] - 2026-05-14

Introduces KeyVox Vibes on iPhone with downloadable local rewrite models, keyboard-side rewrite and format controls, a Vibes trial and unlock flow, and new shared rewrite/runtime packages.

### Added

- KeyVox Vibes on iPhone, including Casual, Polished, and Chill rewrite modes for dictated text.
- New shared `KeyVoxStyleRewrite`, `KeyVoxLocalInference`, and `KeyVoxVibesAdapters` packages for local style rewriting, local GGUF inference, and bundled Vibes LoRA adapters.
- Downloadable local Vibes AI model management in the app, including install, readiness, repair, and delete handling for the rewrite model.
- Style tab and keyboard Vibes controls so users can choose a Vibe, apply it after dictation, compare in-app examples, switch between generated variants from the original dictated text, and restore the latest untouched insertion.
- Keyboard post-dictation format changes for the latest untouched insertion, including reversible Paragraphs and Lists changes from the keyboard.
- Vibes intro, trial, help, and unlock flows with shared StoreKit purchase and restore handling.
- A left-handed keyboard control-strip layout option and expanded keyboard accessory controls for Vibes, Dictionary, and Settings.
- Vibes branding assets, the shared `KeyVoxProducts.storekit` configuration, and local rewrite downloader surfaces in the Style and Settings flows.
- A delayed transcription landing haptic for the iOS keyboard after dictated text lands.
- Vibes onboarding and intro-sheet presentation coordination so the first Vibes introduction waits until onboarding and other feature sheets are eligible.
- Bundled `llama.xcframework` runtime and debug-symbol packaging for the new local inference package.

### Changed

- Integrated local rewrite handling with shared chunk planning, explicit context budgeting, typed local-model errors, output repair, prompt-leak fallback handling, and Chill formatting that preserves meaningful numeric symbols and structure more reliably.
- Integrated shared local inference runtime support with explicit caller-owned context limits, split llama loading and prompting components, packaged adapter support, and versioned package tracking for the shipped runtime and adapters.
- Wired Vibes routing, access checks, restore handling, onboarding presentation, intro and unlock sheet defaults, settings, and keyboard state synchronization across the keyboard and containing app.
- Wired Chill and post-dictation formatting support that preserves meaningful structure and symbols, including paragraphs, lists, email-style tokens, emoji, math-style text, phone numbers, dates, percentages, and numeric separators.
- Updated shared dictation cleanup so built-in `KeyVox Vibes` name handling, spoken decimal and version phrases, and list-marker parsing stay more stable.
- Updated KeyVox Speak text cleanup so numbered list markers written like `1)` read more naturally during copied-text playback.
- Updated Speak settings and sheet flows so setup, unlock, and ready states stay separated, unlocked Speak upsell copy stays hidden, and the keyboard can warn when no dictation model is installed.
- Updated iOS docs, package changelogs, version tracking, and third-party notices to cover the shipped Vibes runtime, adapters, and architecture.

### Fixed

- Fixed shared transcription cleanup for observed leading asterisk censorship artifacts before downstream formatting runs.

### Package versions

KeyVox iOS 1.2.0
  KeyVoxCore           1.0.9
  KeyVoxLocalInference 1.0.0
  KeyVoxParakeet       1.0.3
  KeyVoxStyleRewrite   1.0.0
  KeyVoxTTS            1.0.1
  KeyVoxVibesAdapters  1.0.0
  KeyVoxWhisper        1.0.0

## [1.1.2] - 2026-05-06

Fixes warm keyboard dictation handoff in Messages edit mode so recording starts immediately, missed IPC state updates are reconciled, and completed transcription text is inserted into the edited message field.

### Fixed

- Fixed a Messages edit-mode keyboard dictation handoff where warm recordings could appear flatlined, remain stuck transcribing, or fail to insert text when recording state or transcription-ready notifications were missed.

### Package versions

KeyVox iOS 1.1.2
  KeyVoxCore       1.0.8
  KeyVoxWhisper    1.0.0
  KeyVoxParakeet   1.0.3
  KeyVoxTTS        1.0.0

## [1.1.1] - 2026-05-05

Ships a focused Parakeet dictation fix that removes unsupported prompt priming from the iOS Parakeet path while preserving dictionary correction through post-transcription matching.

### Fixed

- Fixed a Parakeet dictation failure where dictionary prompt text could corrupt the decoder state before audio decoding and cause the beginning of words to be dropped or mangled.
- Removed Parakeet dictionary hint forwarding from the shared iOS dictation service path so Parakeet starts decoding from its normal blank-token state.
- Preserved dictionary correction behavior through the existing shared dictionary matcher instead of relying on unsupported Parakeet prompt hinting.

### Package versions

KeyVox iOS 1.1.1
  KeyVoxCore       1.0.8
  KeyVoxWhisper    1.0.0
  KeyVoxParakeet   1.0.3
  KeyVoxTTS        1.0.0

## [1.1.0] - 2026-04-24

Ships KeyVox Speak as a major iPhone release with local copied-text playback, a new Share extension, keyboard playback controls, native Shortcuts integration, PocketTTS model management, StoreKit unlock support, and shared dictation/runtime refinements.

### Added

- KeyVox Speak copied-text playback on iPhone, powered by the new local `KeyVoxTTS` PocketTTS runtime package for on-device synthesis.
- A Speak Copied Text Home card with local playback, install shortcuts, preparation progress, pause/resume/stop controls, transcript display, replay, replay scrubbing, background-readiness status, and voice switching when multiple voices are installed.
- PocketTTS shared-engine and per-voice installation flows, including install, repair, delete, progress, manifest validation, bundled voice previews, and playback voices for Theo, Anne, Jordan, Sharon, Victoria, Dean, Jon, and Parker.
- Speak Timeout controls so generated audio can stay replayable while KeyVox manages how long the local speech engine stays warm after playback.
- A KeyVox Share extension that can extract shared text, URLs, web/HTML payloads, PDFs, and images, including selectable PDF text, rendered-PDF OCR fallback, image OCR, web article cleanup, and app handoff for immediate playback.
- Keyboard-side KeyVox Speak support with a Speak copied text button, App Group request handoff, playback state reconciliation, pause/resume/stop transport controls, and playback progress display.
- Official KeyVox Speak App Shortcuts routing for copied-text playback through the system Shortcuts surface.
- KeyVox Speak intro, help, install, and unlock sheets with ready-state-aware scene selection and post-onboarding presentation control.
- KeyVox Speak Unlimited StoreKit support, including daily free-speak gating, product loading, purchase, restore, current-entitlement refresh, transaction update handling, and local StoreKit configuration.
- A never-disable option for dictation sessions.
- Third-party notices inside the iOS app and licensing attribution for downloaded PocketTTS model artifacts.
- Built-in dictionary handling for KeyVox and KeyVox Speak names so product terms are corrected and included in dictation hint prompts even before users add custom dictionary entries.

### Changed

- Updated dictation audio coordination so recording and Speak playback hand off cleanly when moving between dictation, voice previews, copied-text playback, and warm monitoring.
- Updated the existing keyboard toolbar to integrate Speak alongside dictation controls only when the shared PocketTTS engine and at least one voice are ready.
- Updated shared TTS text preparation for arrow, slash, dash, line, and punctuation handling so copied text produces more natural speech pauses.
- Updated onboarding, Home, Settings, and Speak copy to match the final KeyVox Speak setup, help, playback, and unlock flow.
- Added debug-only App Store update lookup diagnostics and audio route-transition instrumentation for release validation without adding release logging noise.
- Reorganized iOS app, keyboard, and view source folders by responsibility, including separate composition, feedback, integration, routing, presentation, TTS, Home, Settings, Dictionary, and keyboard transport areas.
- Updated iOS documentation, project membership, package resolution, App Store README copy, app symbols, KeyVox Speak artwork, and app-update policy resources for the release.

### Fixed

- Fixed dictionary tab row state so swipe-exposed rows reset when leaving the Dictionary tab.
- Fixed shared dictation month-led year handling so phrases such as `November 2025` remain calendar references instead of being grouped as large numbers.
- Fixed shared Parakeet handling for short hallucinated or trailing no-speech output by using lexical timing, decoder no-speech probability, trailing-segment filtering, and duration-sensitive single-word confidence thresholds.
- Fixed shared Parakeet decoding for long audio with a final partial chunk so short final utterance tails are rescued and merged instead of being dropped or duplicated across overlapping decode windows.

### Package versions

KeyVox iOS 1.1.0 (build 2)
  KeyVoxCore       1.0.6
  KeyVoxWhisper    1.0.0
  KeyVoxParakeet   1.0.2
  KeyVoxTTS        1.0.0

## [1.0.3] - 2026-04-17

Fixes onboarding progression when users complete keyboard setup out of the expected step order while working through app settings.

### Fixed

- Fixed an onboarding state where users could complete microphone access, enable the KeyVox keyboard, and allow Full Access during the same Settings trip, then return to a fully checked setup screen with no way to continue.
- Fixed onboarding so users who enable the KeyVox keyboard before the dictation model finishes downloading are automatically advanced into the keyboard tour once the model is ready.

## [1.0.2] - 2026-04-09

Adds release-branch update enforcement so unsupported installs can be blocked behind a required App Store upgrade, while preserving spoken version phrases during dictation cleanup.

### Added

- Added App Store update enforcement backed by a minimum-supported-version policy manifest, including shared forced-update state that can gate keyboard usage when an upgrade is required.

### Fixed

- Fixed dictation list detection so spoken semantic-version phrases such as `one point zero point two` stay as prose instead of being reformatted as numbered-list content.

## [1.0.1] Build 3 - App Store - 2026-04-09

Polishes the iOS release branch with a more stable first-open keyboard layout, fully visible symbol popups on compact devices, and more responsive live input meter updates during recording startup.

### Changed

- Updated keyboard symbol popup sizing to account for rendered label content and shared popup padding instead of relying on key width alone.
- Moved shared live meter publication to the audio tap path before the recorder's `MainActor` UI update hop.

### Fixed

- Fixed symbol popup placement so edge keys such as `@` stay fully visible instead of clipping against the keyboard bounds on compact devices.
- Fixed the initial iOS keyboard presentation so first-open layout state applies cleanly and the cancel control visibility no longer destabilizes the release keyboard layout.
- Fixed stale live meter samples during cold-start recording handoff so the keyboard indicator receives live input updates sooner.

## [1.0.0] Build 11 - App Store - 2026-04-01

Improves iOS keyboard launch stability by removing a crash-prone microphone logo rendering path that could prevent the keyboard from appearing for some users.

### Changed

- Updated the branded keyboard logo bar to rasterize its microphone asset before display instead of relying on live vector template styling during keyboard layout.
- Switched the keyboard logo bar appearance refresh path to the iOS 17 trait change registration API.

### Fixed

- Fixed a keyboard extension crash in `KeyboardLogoBarView` triggered while rendering the toolbar microphone image during layout.
- Fixed a failure mode where affected users could not bring up the KeyVox keyboard because the extension crashed before presentation completed.

## [1.0.0] Build 10 - TestFlight - 2026-04-01

Refines the iOS onboarding and settings experience by keeping the keyboard tour input anchored to the screen width, surfacing clearer model download sizes, and splitting model-management UI into a dedicated settings extension.

### Changed

- Extracted the release-facing `Active Model` settings section into `SettingsTabView+Models.swift` to keep `SettingsTabView` lighter and easier to maintain.
- Added approximate uninstalled model size labels in Settings for Whisper Base and Parakeet TDT v3.
- Updated the iOS code map and engineering notes to reflect the extracted settings model-management surface.

### Fixed

- Fixed the onboarding keyboard tour input bar so long dictated text no longer expands the field beyond the screen width.
- Fixed `AutoFocusTextField` sizing behavior in SwiftUI layouts by removing unwanted horizontal intrinsic-width pressure.

## [1.0.0] Build 9 - TestFlight - 2026-03-31

Stabilizes the iOS keyboard presentation lifecycle so repeated globe-key swaps no longer accumulate retained keyboard trees, while preserving the active keyboard when the host app backgrounds and returns.

### Changed

- Refactored the iOS keyboard controller so presentation-tree creation, teardown, and host lifecycle handling are owned by dedicated presentation lifecycle helpers instead of being spread across the main controller file.
- Updated the keyboard lifecycle to create its presentation tree only on the real appearance path instead of during controller preload.
- Added controller-scoped debug lifecycle counters and regression seams for validating keyboard presentation creation and teardown behavior.
- Updated the iOS engineering notes and codemap to document the keyboard’s presentation-scoped lifecycle rules and host background/foreground behavior.

### Fixed

- Fixed a keyboard extension memory leak where repeated globe-key hide/show cycles could retain full keyboard presentation trees and steadily increase extension memory usage.
- Fixed retained keyboard key-grid, blur-view, and controller accumulation during repeated presentation swaps in the iOS keyboard extension.
- Fixed a regression where backgrounding the host app with the keyboard visible could leave the keyboard blank when returning to the foreground until the user cycled input modes again.

## [1.0.0] Build 8 - TestFlight - 2026-03-30

Improves iPhone dictation accuracy and reliability with better spoken-number, date, list, colon, math, and Parakeet runtime handling across the shared package layer used by the beta.

### Changed

- Improved spoken large-number normalization so thousand-scale quantities are cleaned up earlier in post-processing and read more naturally in sentence context.
- Improved month-led date normalization and protected spoken years from being regrouped into large-number output.
- Refined colon association handling for title-and-subtitle style dictation phrases such as labels, announcements, and headings.
- Tightened list detection so ordinary prose is less likely to be reformatted as a numbered list, while genuine dictated lists continue to format more reliably.
- Improved list trailing-text splitting so reminder-style sentences after a list item break out more naturally instead of being folded into the last item.
- Improved Parakeet runtime tensor handling and decoder projection normalization for steadier Core ML transcription behavior in the shared runtime layer.
- Hardened half-precision Parakeet tensor storage handling in the shared runtime package.

### Fixed

- Fixed false list formatting for spoken prose patterns that contained incidental number words but were not intended to be lists.
- Fixed cases where spoken time phrases such as `five PM` could interfere with list detection.
- Fixed cases where short final list items could fail to split cleanly before trailing commentary or reminder text.
- Fixed a regression where conjunctions such as `and` could be dropped before normalized thousand-scale quantities.
- Fixed several spoken math-equation normalization regressions involving compound numbers and exponent phrasing.

## [1.0.0] Build 7 - TestFlight - 2026-03-30

Adds model-managed Parakeet support to the iOS beta, including active model selection, per-model downloads, and a refreshed settings flow for managing on-device dictation models.

### Added

- On-device Parakeet TDT v3 as an installable dictation model alongside Whisper Base.
- A new `Active Model` settings section for choosing the installed dictation model and managing model downloads directly in the app.
- Model-aware iOS download, repair, and removal flows for Whisper Base and Parakeet TDT v3.
- Local active-model persistence so iPhone dictation can reopen with the user’s selected installed model.
- iOS migration support for moving existing Whisper installs into the new rooted `Models/whisper` layout.

### Changed

- Refactored iOS model management around model IDs instead of a single Whisper-only install path.
- Updated iOS transcription routing to follow the selected active dictation model while keeping onboarding Whisper-first.
- Replaced the previous debug-only model controls in Settings with the new release-facing model management UI.
- Updated keyboard model availability checks to follow the rooted model layout and active installed model state.

### Fixed

- Restored compatibility for older iOS model install manifests during app upgrades.
- Tightened installed-model validation so incomplete Whisper installs are no longer treated as ready.
- Prevented model delete, repair, and download flows from racing active background download jobs or starting a second model install mid-download.
- Improved first-use Parakeet loading behavior so model selection stays responsive and heavy preload work no longer blocks the settings interaction.

## [1.0.0] Build 6 - TestFlight - 2026-03-26

Polishes the iOS keyboard release with newline-aware capitalization, a unified keyboard geometry system, steadier delete behavior in single-line fields, and more natural dictionary entry capitalization.

### Added

- Newline-aware capitalization handling for iOS keyboard insertions so sentence starts stay capitalized after pressing return, including when indentation follows.
- A dedicated `KeyboardLayoutGeometry` owner for live keyboard sizing rules across the key grid and bottom toolbar rows.
- Regression coverage for newline-start capitalization behavior and repeat-delete handling in single-line host fields.
- A custom microphone toolbar icon asset for the iOS keyboard.

### Changed

- Unified keyboard layout geometry so measured key widths drive third-row, bottom-row, and landscape special-key sizing consistently.
- Refined special-key presentation by hiding the visible space-bar label, replacing the return text label with the return symbol, and tuning special-key typography.
- Refreshed the keyboard toolbar microphone presentation with updated icon treatment, glow styling, and speaking-meter gain.
- Changed dictionary entry autocapitalization from word-based behavior to sentence-based behavior for more natural phrase entry.

### Fixed

- Stabilized repeat delete in single-line host fields by tolerating transient empty-context states and avoiding repeated fallback haptics during phantom-empty proxy reads.
- Preserved leading capitalization at new line starts in the iOS keyboard capitalization heuristics.

## [1.0.0] Build 5 - TestFlight - 2026-03-21

Refines the iOS keyboard release with active-call safety messaging, consistent symbol popup alignment, and a lower-memory full access instructions flow.

### Added

- Active phone call detection in the iOS keyboard using a CallKit-backed observer.
- A toolbar warning state that blocks dictation while a phone call is active and preserves warning precedence alongside full access and microphone permission states.
- Keyboard toolbar test coverage for active-call warning behavior and precedence.
- An app version and build footer in the iOS Settings tab.

### Changed

- Shared symbol baseline-offset styling between keyboard keys and popup labels so symbol pages render consistently.
- Updated iOS code map and engineering notes to document the keyboard warning toolbar behavior.

### Fixed

- Full access instructions are now created only when the instructions screen is presented instead of being built hidden during keyboard launch.
- Removed hidden launch-time full-screen instructions view work from the keyboard path to reduce extension memory pressure on affected devices.


## [1.0.0] Build 4 - TestFlight - 2026-03-19

Initial TestFlight release of KeyVox for iPhone.

### Added

- Native iOS custom keyboard extension for system-wide access to KeyVox dictation from any text field.
- Local-first dictation system powered by on-device Whisper (`ggml-base`) for absolute privacy and zero cloud dependency.
- iCloud sync ecosystem for custom dictionaries, weekly word stats, and core style preferences across Mac and iPhone.
- Live Activities and Dynamic Island support to track active dictation sessions with quick-stop system controls.
- Deterministic post-processing pipeline for automatic paragraph detection, list formatting, and cursor-aware smart capitalization.
- Native keyboard interactions including spacebar-trackpad cursor scrubbing, customizable key haptics, caps-lock persistence, and repeating delete.
- Custom phonetic dictionary system to teach KeyVox specific industry jargon, names, and email addresses.
- Smooth, interactive onboarding tour to guide keyboard installation and test your first dictation.
- Syncable weekly word stats tracking across all KeyVox devices.

### Security

- No telemetry.
- No background speech collection.
- No network usage during transcription.

### Notes

KeyVox is designed as a deterministic, local-first dictation tool.  
All speech processing occurs on-device and no user speech data is transmitted or stored remotely.
