"""Pack the pinned training table for direct, bounded random reads."""
import json
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "KeyVoxTextTaggerTraining"))
from dataset import DATA, LOCAL, OUTPUT, TABLE, WORK, digest
from inputs import excluded
from table import read
from packed_table import pack
from verify_index import verify


def vocabulary():
    # Only apostrophes at an outer edge require a lexicon decision in phrases.spans.
    words = set()
    for name in ("lexicon.tsv", "supplement.tsv"):
        path = WORK / name
        pins = json.loads((WORK / "build.json").read_text())
        if digest(path) != pins[name]:
            raise ValueError(name)
        with path.open() as lines:
            for line in lines:
                word = line.partition("\t")[0]
                if (word.startswith("'") or word.endswith("'")) and not excluded(word):
                    words.add(word)
    return sorted(words)


def prepare(directory):
    config = json.loads((OUTPUT / "tagger_config.json").read_text())
    if config["schema"] != 2 or digest(TABLE) != config["sound_alike_sha256"]["en"]:
        raise ValueError("Unrecognized training table")
    tokenizer = OUTPUT / "tokenizer.bin"
    pins = json.loads((DATA / "tokenizer.json").read_text())
    if digest(tokenizer) != pins["table_sha256"] or digest(LOCAL / "english.model") != pins["model_sha256"]:
        raise ValueError("Tokenizer mismatch")
    (directory / tokenizer.name).write_bytes(tokenizer.read_bytes())
    table = read(TABLE)
    edges = vocabulary()
    index = directory / "sound-alike-groups-en.kvs"
    index.write_bytes(pack(table, edges))
    logical_hash = verify(index.read_bytes(), table, edges)
    (directory / "records.sha256").write_text(logical_hash)
    return table, set(edges), dict(schema=3, sound_alike_sha256={"en": digest(index)},
                                   tokenizer_sha256=digest(tokenizer))
