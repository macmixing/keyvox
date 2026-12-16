"""Write the pinned edge-apostrophe spellings that word splitting keeps attached to a word."""
import json
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "KeyVoxTextTaggerTraining"))
from dataset import DATA, LOCAL, OUTPUT, PINS, SOURCES, digest
from lexicon import dictionary


def vocabulary():
    # Only apostrophes at an outer edge require a lexicon decision in phrases.spans.
    source = SOURCES / "cmudict"
    pin, = (p for p in PINS if p["id"] == source.name)
    if digest(source) != pin["sha256"]:
        raise ValueError(source.name)
    words = dictionary(source.read_text().splitlines())
    return sorted(w for w in words if w.startswith("'") or w.endswith("'"))


def prepare(directory):
    tokenizer = OUTPUT / "tokenizer.bin"
    pins = json.loads((DATA / "tokenizer.json").read_text())
    if digest(tokenizer) != pins["table_sha256"] or digest(LOCAL / "english.model") != pins["model_sha256"]:
        raise ValueError("Tokenizer mismatch")
    (directory / tokenizer.name).write_bytes(tokenizer.read_bytes())
    edges = vocabulary()
    apostrophes = directory / "apostrophes-en.txt"
    apostrophes.write_text("\n".join(edges), encoding="utf-8")
    return set(edges), dict(schema=4, apostrophes_sha256={"en": digest(apostrophes)},
                            tokenizer_sha256=digest(tokenizer))
