"""Resolve and authenticate the Phase 1 panel and Phase 2 corpus."""
import json
from pathlib import Path
import sys

TOOLS = Path(__file__).resolve().parents[1]
sys.path[:0] = [str(TOOLS / "Pronunciation/TextTagger"), str(TOOLS / "KeyVoxTextTaggerRuntime")]
# Last, because the panel has its own calibration module.
sys.path.append(str(TOOLS / "KeyVoxEvalRunner/panel"))
from pins import HERE, OUTPUT as DATA, PINS, ROOT, SOURCES, WORK, digest
from verify import verify_pins

OUTPUT = ROOT / "Tools/Models/text-tagger"
MANIFEST = json.loads((DATA / "english.json").read_text())
WINDOWS = WORK / "windows.jsonl"
PANEL = WORK.parent / "random"
LOCAL = WORK.parent / "training"


def check_inputs():
    verify_pins(PINS)
    for path in (WINDOWS, HERE / "sources.lock.json"):
        if digest(path) != MANIFEST[path.name]:
            raise ValueError(f"Unexpected corpus input {path.name}")
    for pin in PINS:
        if pin["id"] in {"profanity-list", "hatecheck"} and digest(SOURCES / pin["id"]) != pin["sha256"]:
            raise ValueError("Unexpected exclusion data")
    LOCAL.mkdir(exist_ok=True)


def save(path, data):
    path.write_text(json.dumps(data, indent=2, sort_keys=True) + "\n")
