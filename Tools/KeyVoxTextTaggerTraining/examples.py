"""Align both tokenizations to the same verified synthetic labels, one shard at a time."""
import bisect
from concurrent.futures import ProcessPoolExecutor
import json
import os

import numpy as np
import sentencepiece
from tokenizers import Tokenizer

from dataset import DATA, LOCAL, digest
from index_table import vocabulary
from piece_ranges import piece_ranges
from labels import CASE, GAP
from manifest import lineage
from phrases import spans
from shards import read

RUN = LOCAL.parent / "phase5"
PINS = {
    "tokenizer.json": "197d4cc5406ee12cc50c8b5511f2393cc32d9db321545979ce041c1199178356",
    "config.json": "3b0eea47c4734682370b66dbd73d655f1100387f683d7c69015f33aa1bac1be9",
    "pytorch_model.bin": "be7c9ce2af947fb5bb17a3bc919552f898c5ef4164bf0a7190cf25a0f98f85b6",
}
BOUNDARY = ["keep", *GAP]
CASING = ["keep", *CASE]


def entries(data):
    # The pinned Phase 5 manifest also lists the variants built for retired sound-alike labels.
    return data["base"] + data.get("additional", [])


def manifest():
    data = json.loads((DATA / "shards.json").read_text())
    if data["inputs"] != lineage() or data["calibration_sha256"] != digest(DATA / "calibration.json"):
        raise ValueError("Training input mismatch")
    shards = entries(data)
    if len({s["sha256"] for s in shards}) != len(shards):
        raise ValueError("Duplicate shard")
    return shards


def load_inputs():
    global teacher, student, edges
    teacher = Tokenizer.from_file(str(RUN / "tokenizer.json"))
    student = sentencepiece.SentencePieceProcessor(model_file=str(LOCAL / "english.model"))
    edges = set(vocabulary())


def teacher_endpoints(parts, starts, ends):
    # Zero-width fallback bytes belong to the following scalar.
    start_set = set(starts)
    return [(bisect.bisect_left(starts, a) if a in start_set else bisect.bisect_right(ends, a),
             bisect.bisect_left(starts, b) - 1) for a, b, _ in parts]


def encode(row):
    text = row["text"]
    parts = list(spans(text, edges))
    assert len(parts) == len(row["casing"])
    t = teacher.encode(text)
    s = student.encode(text, out_type="immutable_proto").pieces
    ids = t.ids
    tp = teacher_endpoints(parts, *zip(*t.offsets[1:-1]))
    sp = piece_ranges(student, s, parts)
    boundaries = dict(row["boundary"])
    words = []
    for i, ((a, b), (c, d), case) in enumerate(zip(tp, sp, row["casing"], strict=True)):
        assert 0 <= a <= b < len(ids)-2 and 0 <= c <= d < len(s)
        words.append((a+1, b+1, c, d, BOUNDARY.index(boundaries[i]) if i in boundaries else -1,
                      CASING.index(case) if case else -1))
    return ids, [p.id for p in s], words


def prepare(shard):
    path = RUN / (shard["sha256"] + ".npz")
    rows = sorted(map(encode, read(shard)), key=lambda row: len(row[0]))
    sizes = np.array([[len(field) for field in row] for row in rows], dtype=np.int32)
    if sizes[:, 2].sum() != shard["heard_words"]:
        raise ValueError("Word count mismatch")
    arrays = [np.asarray([v for field in column for v in field], dtype=np.int32)
              for column in zip(*rows)]
    with path.with_suffix(".partial").open("wb") as out:
        np.savez(out, offsets=np.vstack([np.zeros(3, dtype=np.int64), sizes.cumsum(0)]),
                 teacher=arrays[0], student=arrays[1], words=arrays[2])
    path.with_suffix(".partial").replace(path)
    return path.name


if __name__ == "__main__":
    for name, pin in PINS.items():
        if digest(RUN / name) != pin:
            raise ValueError(name)
    if digest(LOCAL / "english.model") != json.loads((DATA / "tokenizer.json").read_text())["model_sha256"]:
        raise ValueError("Student tokenizer")
    os.environ["TOKENIZERS_PARALLELISM"] = "false"
    with ProcessPoolExecutor(6, initializer=load_inputs) as pool:
        for i, result in enumerate(pool.map(prepare, manifest())):
            print(i, result, flush=True)
