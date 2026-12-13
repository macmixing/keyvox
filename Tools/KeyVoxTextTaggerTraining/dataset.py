"""Resolve and authenticate the Phase 1 panel and Phase 2 corpus."""
import json
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "Pronunciation/TextTagger"))
from pins import HERE, OUTPUT, PINS, ROOT, SOURCES, WORK, digest
from verify import verify_pins

DATA = ROOT / "ModelTraining/datasets/text-tagger"
MANIFEST = json.loads((DATA / "english.json").read_text())
WINDOWS = WORK / "windows.jsonl"
PANEL = WORK.parent / "random"
LOCAL = WORK.parent / "training"
TABLE = OUTPUT / "sound-alike-groups-en.tsv"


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
