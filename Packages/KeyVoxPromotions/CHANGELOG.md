# Changelog

All notable changes to `KeyVoxPromotions` will be documented in this file.

The format loosely follows Keep a Changelog, and the package uses semantic versioning for shared promotion behavior within the KeyVox monorepo.

---

## [2.0.0] - 2026-11-29

Campaigns can open a screen in the app, show only while they still apply, and be browsed together, and the manifest is read leniently so later additions never break hosts already shipped.

### Includes

- Raised the manifest `schemaVersion` to `2`. Hosts that read version `1` keep their cached or bundled campaigns until they update.
- Moved production state to a new namespace, so no install carries state saved for schema 1 campaigns.
- Read campaigns one by one: a campaign that cannot be read, fails `PromotionCampaignValidator`, or repeats an earlier ID is dropped alone instead of rejecting the manifest.
- Let optional parts fall back instead of dropping a campaign: an unreadable icon becomes the app icon, unreadable sharing is left out along with each translation's share title, an unreadable or invalid translation drops only that language. A `showWhile` that cannot be read drops its campaign, so an unknown condition never lets it show.
- Skipped targets for platforms the package does not know instead of dropping the campaign.
- Changed `PromotionAction` to a web page (`.web`) or a named app screen (`.screen`); a campaign whose screen the host does not list is not shown.
- Added `showWhile` to campaigns, facts that must all hold for the campaign to show.
- Added `dismissible` to campaigns and `PromotionCenter.dismissCampaign(withID:)`, so a card can offer a close button that hides its campaign for good; a missing or unreadable value shows no close button.
- Added `hideAfterAction` to campaigns and `PromotionCenter.recordAction(forCampaignID:)`, so a campaign stops showing once its button is used; `PromotionUsedCampaignOptions` shows used campaigns again or forgets some or all of them for debugging.
- Added a file-backed `PromotionStateStore`, shared per file through `PromotionStateStore.shared(fileURL:)`, and a `stateDirectory` for `PromotionCenter`, for platforms such as Android whose user defaults are not saved to disk.
- Added the screens and facts a host reports to `PromotionAudience`, the browsable `PromotionCenter.campaigns`, and `PromotionCenter.updateFacts(_:)`, which re-selects when the facts change.
- Replaced the timed rotation and the manifest `selection` setting: the first campaign the user can make go away, `PromotionCampaign.canGoAway`, leads in manifest order, and once only lasting campaigns are left they take turns leading, passing the turn on each cold launch, when a new `PromotionCenter` starts with a turn saved by an earlier launch. `PromotionSelectionState` now holds only the campaign whose turn it is.
- Added an iOS swipe typing campaign, first in the manifest, with no button and a close button, translated into German, Spanish, and French.
- Added an iOS split keyboard campaign after the languages campaign, with no button and a close button, shown only while the `device-has-hinge` fact holds and hidden for good once its close button is used, translated into German, Spanish, and French.
- Gave every other iOS campaign a button: the languages, Classic theme, keyboard settings, and Compact Keys campaigns open Keyboard settings or Keyboard languages, and the text replacement campaign opens the iPhone Settings app.
- Showed the languages, Classic theme, and Compact Keys campaigns only while they still apply, hid the languages, keyboard settings, and text replacement campaigns once their button or close button is used, and hid the swipe typing campaign once its close button is used.
- Retitled the iOS languages campaign "Type and swipe in your voice" and translated the new title and every new button title into German, Spanish, and French.

## [1.2.0] - 2026-11-11

Campaigns can carry wording for each language, and hosts show the user's language with the base wording as the fallback.

### Includes

- Added optional `localizations` to campaigns, keyed by language code, with title, message, button title, and share title.
- Added `PromotionCampaign.copy(forLanguage:)`, which matches the exact language code first, then its base language, and otherwise returns the base wording.
- Validated translated wording with the same rules as the base wording: no empty title or message, and a button or share title only when the campaign has that action or sharing link.
- Kept the manifest schema at version `1`; hosts that predate the field ignore it.
- Named the Compact Keys feature as Compact Keys in the iOS and Android compact keys campaigns, in English and in every translation.
- Added German, Spanish, and French wording to the iOS, macOS, and Android campaigns.
- Added Latin American Spanish (`es-419`) wording to every campaign, using Latin American names such as `Configuración` and `Reemplazar texto` where they differ from Spain Spanish.
- Added Canadian French (`fr-CA`) wording to every campaign, with no space before `?` and `!` and `Appuyez de façon prolongée` where it differs from France French.

### Notes

- `1.2.0` tracks translated campaign wording.

---

## [1.1.0] - 2026-09-12

Shared campaign delivery now supports Android alongside the existing Apple clients.

### Includes

- Added Android as a first-class promotion platform for manifest eligibility and campaign selection.
- Added Android campaign definitions to the bundled promotion manifest.
- Added configurable resource-bundle resolution so each client can provide the package resources from its own runtime layout.
- Moved promotion state publishing behind the shared cross-platform state abstraction while preserving native observation on Apple platforms.

### Notes

- `1.1.0` extends the existing campaign source of truth to Android without changing iOS or macOS campaign behavior.

---

## [1.0.0] - 2026-08-26

Initial shared campaign delivery and selection system for KeyVox on iOS and macOS.

### Includes

- JSON campaign models with platform, app-version, date, icon, action, and sharing metadata.
- Validated remote-manifest loading with a last-known-good local cache.
- Stable static or interval-based campaign selection in manifest order.
- Debug-only bundled-manifest and campaign-ID preview support without changing production selection state.
- Initial Compact Keys, KeyVox for Mac, and KeyVox Keyboard for iPhone campaigns.
- Deterministic regression coverage for manifest validation, eligibility, selection, caching, and preview behavior.

### Notes

- `1.0.0` establishes the UI-independent campaign source of truth consumed by the platform-native KeyVox app views.
