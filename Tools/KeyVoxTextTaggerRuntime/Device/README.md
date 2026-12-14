# Transcription AU device benchmark

Use this after the Mac and Simulator measurements meet the Phase 4 targets. This
build has its own app ID, AU component subtype and extension ID. It uses no
KeyVox app group, keyboard, dictation session, microphone or installed models.
The project generator copies the iOS project into a fresh temporary directory,
keeps the Transcription AU target and adds a benchmark request to its message
channel. The host asks for an out-of-process AU and checks its bundle ID and
process ID on every reply.

## Prepare and sign

Run from the repository root with Xcode selected and Homebrew Python 3. Supply a
directory containing only the benchmark inputs. The generator copies its entire
contents into the host's `text-tagger` folder. It builds
the [package benchmark](../../../Packages/KeyVoxTextTagger/Tests/KeyVoxTextTaggerTests/Benchmark.swift) and `KeyVoxTextTagger` in the AU.
Regenerate after changing the benchmark, AU sources or fixtures.

```zsh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
FIXTURES=/absolute/path/to/fixtures
WORK="$(/opt/homebrew/bin/python3 Tools/KeyVoxTextTaggerRuntime/Device/prepare.py "$FIXTURES")"
PROJECT="$WORK/TaggerBench.xcodeproj"
APP="$WORK/DerivedData/Build/Products/Release-iphoneos/TaggerBench.app"
```

The generated targets use automatic signing with the iOS project's team.
Use an Apple development account in Xcode with access to that team, a paired
iPhone 13 Pro with Developer Mode enabled and its registered device UDID.
Automatic provisioning can register the two benchmark IDs and update profiles.
For a build-only check, replace the destination with `generic/platform=iOS`
and `-allowProvisioningUpdates` with `CODE_SIGNING_ALLOWED=NO`. Only a signed
build can be installed.

```zsh
DEVICE='replace-with-iPhone-UDID'
xcodebuild -project "$PROJECT" -scheme TaggerBench -configuration Release \
  -destination "platform=iOS,id=$DEVICE" -derivedDataPath "$WORK/DerivedData" \
  -allowProvisioningUpdates ENABLE_TESTABILITY=YES build
```

## Run and retrieve

Keep the phone unlocked and the test host in the foreground. Only a launch with
a fresh run UUID requests a benchmark. The host stores the reply in its own
cache. Use a new UUID for each run, including after a failure.

```zsh
HOST=com.cueit.keyvox.taggerbench
xcrun devicectl device install app --device "$DEVICE" "$APP"
RUN="$(uuidgen)"
xcrun devicectl device process launch --device "$DEVICE" --terminate-existing "$HOST" benchmark "$RUN"
```

When the phone displays `Saved` and the current UUID, copy that log.

```zsh
xcrun devicectl device copy from --device "$DEVICE" \
  --domain-type appDataContainer --domain-identifier "$HOST" \
  --source "Library/Caches/$RUN.log" --destination "$PWD/$RUN.log"
cat "$RUN.log"
```

Check the run UUID, distinct host and AU PIDs, and the extension ID
`com.cueit.keyvox.taggerbench.transcription-au` above the benchmark output. After timing, the AU runs the same projection, attention and forward parity checks as the package suite. Testability exposes internal math to this isolated probe.
An `ERROR` log or missing result supplies no measurement. The benchmark measures
the tagger in the AU process with dictation services still idle.
After saving the result outside the temporary directory, discard the generated
directory printed by `print -r -- "$WORK"`.
