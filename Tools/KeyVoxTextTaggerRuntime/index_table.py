"""Pack the pinned training table for direct, bounded random reads."""
from itertools import chain
import json
from os.path import commonprefix
from pathlib import Path
import struct
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "KeyVoxTextTaggerTraining"))
from dataset import DATA, LOCAL, OUTPUT, TABLE, WORK, digest
from inputs import excluded
from table import read

BLOCK = 16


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


def pack(table, affixes):
    keys = sorted(set(table).union(chain.from_iterable(table.values())))
    ids = {key: i for i, key in enumerate(keys)}
    offsets = bytearray()
    records = bytearray()
    for index, key in enumerate(keys):
        raw = key.encode()
        if index % BLOCK == 0:
            offsets.extend(struct.pack("<I", len(records)))
            previous = b""
        shared = min(255, len(commonprefix((previous, raw))))
        choices = table.get(key, ())
        records.extend((shared, len(choices)))
        records.extend(raw[shared:] + b"\0")
        for candidate in choices:
            records.extend(ids[candidate].to_bytes(3, "little"))
        previous = raw
    edges = "\n".join(affixes).encode()
    return (struct.pack("<4sIIII", b"KVS1", BLOCK, len(keys),
                        max(len(key.split()) for key in table), len(edges))
            + edges + offsets + records)


def verify(data, table):
    """Replay every block and compare all candidate IDs in rank order."""
    keys = sorted(set(table).union(chain.from_iterable(table.values())))
    magic, step, count, longest, edges = struct.unpack_from("<4sIIII", data)
    if (magic, count, longest) != (b"KVS1", len(keys), max(len(key.split()) for key in table)):
        raise ValueError("Invalid header")
    offsets = 20 + edges
    base = cursor = offsets + 4 * ((count + step - 1) // step)
    for i, expected in enumerate(keys):
        if i % step == 0:
            if struct.unpack_from("<I", data, offsets + 4 * (i // step))[0] != cursor - base:
                raise ValueError("Invalid block offset")
            key = b""
        shared, size = data[cursor:cursor+2]
        end = data.index(0, cursor + 2)
        key = key[:shared] + data[cursor+2:end]
        cursor = end + 1
        actual = []
        for _ in range(size):
            actual.append(keys[int.from_bytes(data[cursor:cursor+3], "little")])
            cursor += 3
        if key.decode() != expected or actual != table.get(expected, []):
            raise ValueError(f"Packed table mismatch at {i}")
    if cursor != len(data):
        raise ValueError("Trailing records")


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
    verify(index.read_bytes(), table)
    return table, set(edges), dict(schema=3, sound_alike_sha256={"en": digest(index)},
                                   tokenizer_sha256=digest(tokenizer))
