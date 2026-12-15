"""Generate an isolated copy of the iOS project with a benchmark-only host."""

import argparse
from pathlib import Path
import plistlib
import shutil
import subprocess
import tempfile


DEVICE = Path(__file__).resolve().parent
ROOT = DEVICE.parents[2]
IOS = ROOT / "iOS"
PROJECT = IOS / "KeyVox iOS.xcodeproj"
HOST = "TaggerBench"
BUNDLE = "com.cueit.keyvox.taggerbench"
AU = "KeyVox Transcription AU"
TAGGER = "KeyVoxTextTagger"
# The containing app bundles these for the dictation pipeline's linguistic analyzer.
LINGUISTIC = ("averaged-perceptron-tagger-eng", "wordnet-3.0")


def insert(path, marker, replacement):
    source = path.read_text()
    if source.count(marker) != 1:
        raise ValueError(f"Expected exactly one {marker!r} in {path}")
    path.write_text(source.replace(marker, replacement))


def stage_sources(work, fixtures, dictation, shared):
    host, au = work / HOST, work / AU
    host.mkdir()
    # Use the same AU discovery entitlement as the installed dictation hosts.
    (work / "Host.entitlements").write_bytes(plistlib.dumps({"inter-app-audio": True}))
    shutil.copytree(fixtures, host / "text-tagger")
    if dictation:
        shutil.copytree(dictation, host / "dictation")
        for name in LINGUISTIC:
            shutil.copytree(ROOT / "Tools/Models" / name, host / name)
    shutil.copytree(IOS / AU, au, ignore=shutil.ignore_patterns("*.entitlements"))
    for relative in shared:
        source = IOS / "KeyVox iOS" / relative
        target = au / "Shared" / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source, target)

    # Give this component a separate registration alongside the installed AU.
    info = au / "Info.plist"
    plist = plistlib.loads(info.read_bytes())
    component, = plist["NSExtension"]["NSExtensionAttributes"]["AudioComponents"]
    contract = au / "Shared/App/Integration/TranscriptionAUContract.swift"
    insert(contract, f'fourCharacterCode("{component["subtype"]}")', 'fourCharacterCode("kvtb")')
    component.update(subtype="kvtb", name="KeyVox: TaggerBench", description=HOST)
    info.write_bytes(plistlib.dumps(plist))
    shutil.copy(contract, host)

    for folder in (host, au):
        shutil.copy(DEVICE / "BenchmarkRequest.swift", folder)
    for name in ("BenchmarkHost.swift", "BenchmarkClient.swift"):
        shutil.copy(DEVICE / name, host)
    for name in ("AUBenchmark.swift", "AUDictationProbe.swift", "ProcessMemorySampler.swift", "RecordingTextTagger.swift"):
        shutil.copy(DEVICE / name, au)
    for name in ("Benchmark.swift", "ParityProbe.swift", "EveryBreakJoinInput.swift"):
        shutil.copy(ROOT / "Packages/KeyVoxTextTagger/Tests/KeyVoxTextTaggerTests" / name, au)

    # Reuse the actual AU's bundle lookup and channel. Intercept only benchmark messages.
    insert(au / "App/TranscriptionAUServiceRegistry.swift",
           "private nonisolated static var containingAppBundleURL",
           "nonisolated static var containingAppBundleURL")
    method = "func callAudioUnit(_ message: [AnyHashable: Any]) -> [AnyHashable: Any] {"
    insert(au / "Core/TranscriptionAUMessageChannel.swift", method,
           "private let benchmark = AUBenchmark()\n\n    " + method + """
        if let id = message[BenchmarkRequest.run] as? String {
            return benchmark.reply(to: id, kind: message[BenchmarkRequest.kind] as? String)
        }""")
    # Dictation runs read the models bundled with the host and can turn seam re-decodes off.
    registry = au / "App/TranscriptionAUServiceRegistry.swift"
    insert(registry, "modelPathResolver: modelLocator.resolvedWhisperModelPath,",
           'modelPathResolver: { AUDictationProbe.model("whisper/ggml-base.bin").path },')
    insert(registry, "textTagger: { DictationTextTagger.load(resources: Self.containingAppBundleURL) }",
           "textTagger: { RecordingTextTagger(DictationTextTagger.load(resources: Self.containingAppBundleURL)) }")
    insert(registry, "ParakeetService(modelURLResolver: modelLocator.resolvedParakeetModelDirectoryURL)",
           'ParakeetService(modelURLResolver: { AUDictationProbe.model("parakeet") })')
    insert(au / "Core/TranscriptionAUSession.swift",
           "if let session = DictationSeamRedecodeSession(",
           "if AUDictationProbe.seamRedecodesEnabled, let session = DictationSeamRedecodeSession(")
    insert(au / "Core/TranscriptionAUSession.swift",
           "let seamRedecodes = self.seamRedecodes\n",
           "let seamRedecodes = self.seamRedecodes\n        AUDictationProbe.lastSeamRedecodes = seamRedecodes\n")


def prepare(work, fixtures, dictation):
    project = plistlib.loads(subprocess.check_output([
        "plutil", "-convert", "xml1", "-o", "-", PROJECT / "project.pbxproj",
    ]))
    objects = project["objects"]
    root = objects[project["rootObject"]]
    targets = {objects[t]["name"]: t for t in root["targets"]}
    host_id, au_id = targets["KeyVox iOS"], targets[AU]
    host, au = objects[host_id], objects[au_id]
    host_group, = host["fileSystemSynchronizedGroups"]
    au_group, = au["fileSystemSynchronizedGroups"]
    shared, = (objects[e]["membershipExceptions"] for e in objects[host_group]["exceptions"]
               if objects[e].get("target") == au_id)
    stage_sources(work, fixtures, dictation, shared)

    # Keep the AU target and the packages it links, which already include the tagger.
    names = {objects[d]["productName"] for d in au["packageProductDependencies"]}
    if TAGGER not in names:
        raise SystemExit(f"The AU target no longer links {TAGGER}")
    root["packageReferences"] = [p for p in root["packageReferences"]
                                 if Path(objects[p].get("relativePath", "")).name in names]
    for ref in root["packageReferences"]:
        objects[ref]["relativePath"] = str((IOS / objects[ref]["relativePath"]).resolve())

    # Retain the two host links that make Xcode embed the AU's dynamic frameworks.
    root["targets"] = [host_id, au_id]
    root["attributes"].pop("TargetAttributes")
    objects[root["mainGroup"]]["children"] = [host_group, au_group, root["productRefGroup"]]
    objects[root["productRefGroup"]]["children"] = [host["productReference"], au["productReference"]]
    objects[host["productReference"]]["path"] = HOST + ".app"
    folders = ["text-tagger"] + (["dictation", *LINGUISTIC] if dictation else [])
    objects[host_group].update(path=HOST, explicitFolders=folders, exceptions=[])
    embeds = [d for d in host["packageProductDependencies"]
              if objects[d]["productName"] in {"KeyVoxVoiceActivity", "KeyVoxLocalInference"}]
    host.update(name=HOST, productName=HOST, packageProductDependencies=embeds)
    host["dependencies"] = [d for d in host["dependencies"] if objects[d]["target"] == au_id]
    for phase in host["buildPhases"]:
        entry = objects[phase]
        entry["files"] = [f for f in entry["files"] if objects[f].get("fileRef") == au["productReference"]
                          or objects[f].get("productRef") in embeds]

    def configurations(target):
        for key in objects[target["buildConfigurationList"]]["buildConfigurations"]:
            yield objects[key]["name"], objects[key]["buildSettings"]

    for _, settings in configurations(au):
        settings.pop("CODE_SIGN_ENTITLEMENTS")
        settings.update(PRODUCT_BUNDLE_IDENTIFIER=BUNDLE + ".transcription-au",
                        INFOPLIST_KEY_CFBundleDisplayName=HOST)
    for config, settings in configurations(host):
        source = dict(configurations(au))[config]
        orientations = {k: v for k, v in settings.items() if k.startswith("INFOPLIST_KEY_UISupportedInterfaceOrientations")}
        settings.clear()
        settings.update(orientations)
        for key in ("CURRENT_PROJECT_VERSION", "MARKETING_VERSION", "IPHONEOS_DEPLOYMENT_TARGET",
                    "DEVELOPMENT_TEAM", "CODE_SIGN_STYLE", "TARGETED_DEVICE_FAMILY", "SWIFT_VERSION"):
            settings[key] = source[key]
        settings.update(PRODUCT_NAME=HOST, PRODUCT_BUNDLE_IDENTIFIER=BUNDLE, GENERATE_INFOPLIST_FILE="YES",
                        CODE_SIGN_ENTITLEMENTS="Host.entitlements",
                        INFOPLIST_KEY_UILaunchScreen_Generation="YES",
                        INFOPLIST_KEY_UIApplicationSceneManifest_Generation="YES",
                        LD_RUNPATH_SEARCH_PATHS="$(inherited) @executable_path/Frameworks")

    output = work / (HOST + ".xcodeproj")
    output.mkdir()
    (output / "project.pbxproj").write_bytes(plistlib.dumps(project))
    lock = Path("project.xcworkspace/xcshareddata/swiftpm/Package.resolved")
    (output / lock).parent.mkdir(parents=True)
    shutil.copy(PROJECT / lock, output / lock)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("fixtures", type=Path)
    parser.add_argument("--dictation", type=Path,
                        help="Folder with models/whisper (ggml-base.bin and its encoder), models/parakeet "
                             "and clips/*.wav for dictation runs")
    args = parser.parse_args()
    work = Path(tempfile.mkdtemp(prefix="TaggerBench-", dir="/tmp"))
    try:
        prepare(work, args.fixtures.resolve(strict=True),
                args.dictation.resolve(strict=True) if args.dictation else None)
    except Exception:
        shutil.rmtree(work)
        raise
    print(work)
