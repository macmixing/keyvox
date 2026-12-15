# Android host

The Android application and input method live here. The containing application
owns setup and platform entry points. The IME owns the editor connection and its
replaceable presentation. Shared Swift processing remains in `Packages/`.

Open this directory in Android Studio. Use its bundled JDK, or a compatible JDK,
and configure the installed Android SDK through `local.properties` or
`ANDROID_HOME`. Stage the engine first, then build with `./gradlew :app:assembleDebug`. The Gradle wrapper pins
8.13 and verifies its distribution checksum; the Android plugin is pinned to
8.13.2. The application targets API 36 and supports API 28 onward.

## Engine build

`EngineBridge` also cross-compiles [KeyVoxTextTagger](../Packages/KeyVoxTextTagger/README.md) for ARM64.
`EngineSession` gives the post-processor the English dictation tagger, loaded from
the staged `text-tagger` resources on a background queue. Android hands the engine
finished recordings only, so there is no live seam re-decode and chunk joins use
the tagger cut-off. Its locale context
reports automatic language detection, because Android has no dictation-language
setting, and the device country passed through `NativeEngine.initialize`.

Build the existing Android Whisper prefix using `Tools/build-portable-whisper.sh`.
Then supply the installed Swift 6.3.3 compiler, Android SDK shared-library
directory, NDK, Whisper prefix, and an external scratch directory:

```sh
python3 build-engine.py --swift "$SWIFT_COMPILER" \
  --sdk-libraries "$SWIFT_ANDROID_LIBRARIES" --ndk "$ANDROID_NDK_HOME" \
  --whisper-prefix "$WHISPER_PREFIX" --scratch /tmp/keyvox-android-engine-build \
  --profile npu-device --configuration release \
  --qairt-root "$QAIRT_ROOT" --qnn-plugin /tmp/keyvox-qnn-build/libKeyVoxWhisperQnn.so
./gradlew :app:assembleDebug
```

Normal debug and release APKs require the explicit `npu-device` profile, optimized
Swift code, and the verified QNN runtime. Gradle's APK variant does not change the
already staged Swift optimization level. The build fails before packaging if that
profile or any required NPU component is absent. See the [performance
record](Docs/PERFORMANCE.md) for repeated pipeline probes.

The script follows actual ELF dependencies, copies unchanged SwiftPM resource
bundles and their notices, copies the whole `Tools/Models/text-tagger` folder to
`swift-resources/text-tagger`, and stages the result under `app/build/generated/engine`.
It fails if the tagger folder is missing.
`EngineSession` configures `KeyVoxLinguistics_KeyVoxPronunciation.resources` alongside
the Core and analyzer bundles before dictionary matching starts.
Repeat staging after engine/package changes or `gradlew clean`. Gradle fails if
the staged engine is missing. Only arm64 is currently packaged. The generated
native inventory records pre-packaging hashes; Android packaging can strip symbols.

CPU-only testing is isolated from the device keyboard. Stage it explicitly with
`--profile cpu-test`, then build `./gradlew :app:assembleCpuTest`. That APK uses
the separate `org.keyvox.android.cputest` application ID, so installing it cannot
replace the NPU keyboard or its data. CPU-only output is never accepted by normal
debug or release APK variants.

### Optional Qualcomm encoder

Build the first-party plugin against a separately installed QAIRT 2.45.0.260326 SDK:

```sh
cmake -S ../Native/WhisperQNN -B /tmp/keyvox-qnn-build \
  -DCMAKE_TOOLCHAIN_FILE="$ANDROID_NDK_HOME/build/cmake/android.toolchain.cmake" \
  -DANDROID_ABI=arm64-v8a -DANDROID_PLATFORM=android-28 \
  -DANDROID_STL=c++_shared -DCMAKE_BUILD_TYPE=Release -DQAIRT_ROOT="$QAIRT_ROOT"
cmake --build /tmp/keyvox-qnn-build --parallel
```

The engine staging command above verifies the pinned runtime and notice hashes
before packaging. The checked-in Gradle heap setting accommodates the retained
native runtime and notice payload during APK compression.

The existing Download action installs the verified optional encoder on supported
hardware, including when Base is already present. Failure preserves Base readiness
and exposes retry. This is currently validated for SM8850, with CPU fallback on
other hardware. DSP library setup belongs to the Android host; models and download
ownership remain outside Core.

See [provenance and distribution status](../Tools/Licenses/Whisper-QNN/PROVENANCE.md)
before redistributing Qualcomm-containing builds. The retained SDK notices, Eigen MPL license, and pinned source-access notice must
accompany Qualcomm-containing distributions.

## Current capability

- FUNCTIONAL: installable containing app, keyboard setup links, system IME
  registration, keyboard switching, and basic editor operations.
- FUNCTIONAL: editor connection generation changes reject stale destination
  handles. This is a connection primitive, not a completed transcript delivery
  policy.
- FUNCTIONAL: installed JNI/Swift bridge, shared Whisper service, Silero VAD,
  and real Core processing of a caller-provided speech recording.
- FUNCTIONAL: Android-owned perceptron and WordNet linguistic capabilities are
  injected into Core and Whisper segment assembly, and the engine logs its exact
  selected implementation.
- FUNCTIONAL: app-owned download and SHA-256 verification of the exact shared
  iOS Whisper Base artifact. Weights are downloaded, not bundled in the APK.
- FUNCTIONAL: microphone start from the keyboard in another app; capture continues
  after Home. Keyboard cancellation releases capture, and a subsequent recording
  starts. Stop runs captured samples through the engine and returns to idle.
- FUNCTIONAL: Home, Dictionary, and Style tabs backed by Android-owned state and
  shared engine boundaries.
- FUNCTIONAL: dictionary list, sort, add, edit, delete, persistence, recovery, and
  casing-cache refresh through the shared dictionary owner.
- FUNCTIONAL: persisted paragraph/list settings and keyboard controls for safe
  deterministic variants of the latest untouched dictation.
- FUNCTIONAL: KeyVox keyboard presentation, editor-aware insertion, selection
  replacement, Unicode handling, stale-editor rejection, and text-preserving
  failure behavior.
- UNRESOLVED: warm idle microphone sessions, lock-screen/interruption recovery,
  process-death recovery, language/model presentation, onboarding, billing, and
  resumable download behavior.

The containing app has no dictation controls. Start/stop/cancel belong to the
keyboard. A process-owned `DictationSession` publishes semantic state; the Android
service owns microphone and processing lifetime. The platform-required foreground
notice has no dictation action buttons. Results target the original editor
generation; if that connection changes, text is retained in session memory and is
not automatically inserted into another field. Product recovery UX remains open.

The bridge's `ModelArtifactInstaller` depends directly on `KeyVoxModels`; Core
does not acquire a model-management dependency. Core accepts an explicit resource
bundle before first access, and Whisper accepts a VAD factory; ordinary Apple
defaults remain unchanged. No lexicon or common-word contents are regenerated.

`EngineBridge/Sources/CAndroidEngine/AndroidMainLoop.c` isolates Swift 6.3.3
libdispatch's CoreFoundation main-queue integration SPI. Android's main Looper
drains the dispatch eventfd, allowing MainActor and DispatchQueue.main to execute
on the Android main thread. This is a pinned compatibility adapter, not a stable
Swift API; revalidate it before changing the toolchain. JNI transports result text
as UTF-8 bytes, preserving non-BMP characters.

The release app has no dictation text field. `EditorTestActivity` exists only in
the debug source set and can be launched with:

```sh
adb shell am start -n org.keyvox.android/.debug.EditorTestActivity
```

The minimal controls are integration surfaces, not the product design. Activity
visibility and IME view visibility must not become owners of microphone lifetime.
No iOS source is extracted or modified by this host.

## Localization

The app and keyboard ship in English with German, Spain Spanish, Latin American
Spanish, France French, and Canadian French in `res/values-de`, `res/values-es`,
`res/values-b+es+419`, `res/values-fr`, and `res/values-b+fr+CA`. The Latin American
file repeats the Spanish text with Latin American wording where the regions differ,
such as `Configuración` and `Agregar`. The Canadian file repeats the French text with
no space before `?` and `!` and Canadian wording such as `courriel`.
KeyVox, Speak, KeyVox Vibes, and the dictionary placeholder stay in English. Android
picks the language from the device settings; the app has no in-app language setting.

Each strings file carries `app_language_code`, the language of that folder. The
activity passes it to the engine, which shows promotion cards with
`PromotionCampaign.copy(forLanguage:)` so a card always matches the language of the
rest of the screen and falls back to the base wording. A new language folder needs
its own `app_language_code`.

## Validation

```sh
./gradlew :app:assembleDebug :app:assembleRelease :app:assembleDebugAndroidTest :app:lintDebug
python3 install-npu-device.py --adb "$ANDROID_HOME/platform-tools/adb" \
  --java-home "$JAVA_HOME" --serial "$DEVICE_SERIAL"
adb install -r app/build/outputs/apk/androidTest/debug/app-debug-androidTest.apk
adb shell am instrument -w org.keyvox.android.test/org.keyvox.android.ime.ShellInstrumentation
adb shell am instrument -w -e capture true org.keyvox.android.test/org.keyvox.android.ime.ShellInstrumentation
adb shell am instrument -w -e fixture fixture.f32 org.keyvox.android.test/org.keyvox.android.ime.ShellInstrumentation
```

The NPU installer refuses APKs without the release NPU profile, required QNN/DSP
payload hashes, retained notices, expected package identity, and a valid APK
signature. It preserves immutable digest-named candidates under
`.device-artifacts/`, outside disposable Gradle output, and only advances the
current known-good marker after installation succeeds. Use this installer for the
shared physical device.

The platform instrumentation runner exercises editor replacement, detachment,
and selection deletion without introducing a third-party test runtime.
Physical-device checks also need to exercise the actual IME window, its
navigation-bar insets, and editor operations. SDK platform and framework APIs
remain Android-owned; they are not bundled in the APK.

Capture checks require microphone permission, an unlocked device, and verified
Base weights. The fixture check requires a caller-provided mono 16 kHz Float32
little-endian PCM file in app-private files. Recordings are not distributed as test
assets. It verifies real nonempty processed output, not recognition accuracy.

The protected package includes its staged native libraries with retained
dependency/resource notices; their ELF load segments satisfy 16 KB alignment.

## Distribution

The app adds no third-party Java/UI runtime. The existing Swift 6.3.3 runtime
family is Apache-2.0 with its runtime exception; Foundation's ICU/data and
networking dependencies retain their separate permissive notices. Whisper and
Silero are MIT. Swift Crypto 4.5.2 and its recorded bundled components retain
Apache-2.0/BoringSSL/Fiat/XKCP notices; Swift ASN.1 1.7.2 is a resolved build
dependency. NDK libc++ retains the LLVM/NDK notices. KeyVoxPronunciation's lexicon
and common-word data and KeyVoxCore's file-type data retain their individual licenses. The English
perceptron assets are MIT; WordNet 3.0 lexical indexes retain their separate
commercially distributable notice and advertising restriction. See
`../Tools/Licenses` and the packaged resource notices for exact provenance and
terms. The APK contains both notice sets. The audited Swift package dependency
versions are pinned in `EngineBridge/Package.resolved`.
