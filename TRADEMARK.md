# KeyVox Brand & Trademark Use Policy

Version: 1.1
Owner: Dominic Esposito
Project: KeyVox

## 1) Purpose

This policy defines permitted and restricted uses of the KeyVox name and brand identity, and lists the files and assets that are excluded from the MIT license.

## 2) Code License vs. Trademark Rights

- KeyVox source code is licensed under MIT (see `LICENSE.md`), except for the files and assets listed in section 3.
- Trademark and brand permissions are separate from source-code license permissions.
- No trademark rights are granted through the MIT license.
- "KeyVox", its logos, and related brand elements are reserved. The MIT license does not grant any rights to use the KeyVox name or marks in a manner that suggests affiliation, endorsement, or origin.

## 3) Covered Marks and Excluded Proprietary Assets

This policy applies to:

- The name `KeyVox`
- KeyVox logos, app icons, and related brand imagery
- The excluded files and assets listed below

The MIT License applies to all source code in this repository **except** for the files and assets explicitly listed below.

The following files and assets are **NOT licensed under the MIT License** and remain the exclusive property of Dominic Esposito. They may not be used, copied, modified, or redistributed in any commercial or public-facing project without explicit written permission.

### Excluded Files and Assets

1. Visual assets and brand imagery:
   - `macOS/Resources/Assets.xcassets/`
   - `iOS/KeyVox iOS/Resources/Assets.xcassets`
   - `iOS/KeyVox Widget/Assets.xcassets`
   - `iOS/KeyVox iOS/Resources/DictationShortcutSetup/`
   - `iOS/KeyVox iOS/Resources/Onboarding/`
   - `iOS/KeyVox iOS/Resources/ReturnToHost.mov`
   - `iOS/LaunchLogo.png`
   - `Android/app/src/main/res/drawable/`
   - `Android/app/src/main/res/drawable-nodpi/`
   - `Android/app/src/main/res/mipmap-anydpi-v26/`

   Includes all App Icons, onboarding and Shortcut/Action Button instructional videos, the KeyVox logo, and related brand imagery.
   The current covered onboarding video inventory is `DictationShortcutSetup/ShortcutHero.mov`, `DictationShortcutSetup/AddShortcutPage.mov`, `DictationShortcutSetup/ActionButtonIntro.mov`, `DictationShortcutSetup/ActionButtonSettings.mov`, `DictationShortcutSetup/ActionButtonShortcutOption.mov`, `DictationShortcutSetup/ActionButtonShortcutSelection.mov`, `DictationShortcutSetup/ActionButtonDemoPaste.mov`, `DictationShortcutSetup/ActionButtonDemoHandoff.mov`, `Onboarding/EnableKeyboard.mov`, and `Onboarding/KeyVoxKeyboardSelection.mov`, all rooted under `iOS/KeyVox iOS/Resources/`.

2. `macOS/Views/Components/LogoBarView.swift`  
   `iOS/KeyVox iOS/Views/Components/LogoBarView.swift`  
   `iOS/KeyVox Keyboard/Views/Components/KeyboardLogoBarView.swift`  
   `Android/app/src/main/java/org/keyvox/android/app/presentation/AppLogoView.java`  
   `Android/app/src/main/java/org/keyvox/android/ime/KeyboardLogoBarView.java`  
   The proprietary KeyVox logo system implementation, including the standalone logo treatment and the recording-overlay audio-reactive visual identity.

3. `macOS/Resources/keyvox.icon/`  
   `iOS/KeyVox iOS/Resources/keyvox.icon/`  
   The proprietary app icon package and source imagery.

4. `macOS/Resources/logo.png`  
   The standalone KeyVox logo artwork used in repository branding.

5. `Packages/KeyVoxVibesAdapters/Sources/KeyVoxVibesAdapters/Resources/Adapters/`  
   The KeyVox-trained Vibes LoRA adapter artifacts, including bundled Polished and Casual adapters. These model adapter assets are product-specific KeyVox artifacts and are not MIT-licensed source code.

These visual elements represent the unique brand identity of KeyVox and are reserved for current and future commercial use.

## 4) Allowed Uses (No Prior Approval Required)

You may:

- Make factual references such as "fork of KeyVox" or "based on KeyVox"
- Use nominative references for compatibility, origin, or discussion
- Link to this repository

These references must be accurate and must not imply endorsement or official status.

## 5) Restricted Uses (Require Written Permission)

You may not, without prior written permission:

- Use `KeyVox` as the product, distribution, or company name for a fork
- Use KeyVox logos/icons/brand visuals in redistributed or commercial builds
- Use branding that is confusingly similar to KeyVox
- Represent a fork as official, affiliated, certified, or endorsed by KeyVox

## 6) Fork and Redistribution Requirements

You are free to use, study, modify, and commercially distribute the MIT-licensed source code in this repository.

However, if you fork or redistribute this project, you **must remove** all excluded proprietary assets listed in section 3 and replace them with your own original branding, including:

- A unique application name
- A unique icon
- A distinct visual identity

Your fork may not use branding, visual elements, or design elements that could reasonably be confused with KeyVox.

When redistributing or commercializing a fork of the MIT-licensed code, you must:

1. Rename your application
2. Remove and replace KeyVox-proprietary brand assets listed in section 3
3. Use distinct branding, iconography, and visual identity
4. Avoid market-facing presentation that could cause confusion with KeyVox

## 7) Attribution and Naming Guidance

Acceptable examples:

- "Forked from KeyVox"
- "Built from the MIT-licensed KeyVox source code"

Not acceptable without permission:

- "Official KeyVox build"
- Product naming that suggests it is KeyVox or an official KeyVox edition

## 8) No Implied Endorsement

Using KeyVox source code does not create partnership, sponsorship, endorsement, or certification rights.

## 9) Permission Requests

For trademark or branding permissions, contact the project owner in writing.

## 10) Relationship to LICENSE.md

`LICENSE.md` is the MIT license for this repository's source code. This policy defines the files and assets that license does not cover (section 3) and how the KeyVox name and brand may be used. Third-party components and data are covered by `THIRD_PARTY_NOTICES.md`.
