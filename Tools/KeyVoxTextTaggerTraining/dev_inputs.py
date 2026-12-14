"""Pack the frozen English dev captures like a training shard for batched scoring."""
import functools
import pickle

import numpy as np
from rapidfuzz.distance import Levenshtein
import sentencepiece
from tokenizers import Tokenizer

from alignment import anchors, ellipsis, gaps, words
from dataset import LOCAL, TABLE
import dev
from dev import RUN, captures, correct, underlying
from examples import BOUNDARY, CASING, PINS, digest, read_table, teacher_endpoints
from export import matches_for
from index_table import vocabulary
from labels import CASE, GAP, TERMINALS, before
from piece_ranges import piece_ranges
from phrases import spans

PACKED = RUN / "dev-packed.npz"
STATES = RUN / "dev-packed.npy"
META = RUN / "dev-packed.pkl"


def oracle(row):
    """Judge each possible edit against the verified reference, edit by edit."""
    heard, gold = words(row["inlineText"]), words(row["gold"])
    mapped = dict(anchors(heard, gold))
    gold_gaps = [""] + gaps(row["gold"])[1:]

    def casing(i, action):
        j = mapped.get(i)
        if j is None:
            return "neutral"
        new, old = CASE[action](heard[i]), heard[i]
        if gold[j].replace("’", "'") == new.replace("’", "'"):
            return "helpful"
        if gold[j].replace("’", "'") == old.replace("’", "'"):
            return "harmful"
        return "neutral"

    def boundary(i, action):
        j, k = mapped.get(i), mapped.get(i - 1)
        if j is None or k is None or k != j - 1:
            return "neutral"
        gap = gold_gaps[j].strip()
        if any(mark in gap for mark in TERMINALS):
            return "harmful"
        if gap == GAP[action].strip():
            return "helpful"
        return "helpful" if gap in ("", ",") else "neutral"

    folded_gold = [w.casefold().replace("’", "'") for w in gold]
    folded = [w.casefold().replace("’", "'") for w in heard]
    distance = Levenshtein.distance(folded, folded_gold)

    def sound(a, b, value):
        # Closer to the verified words is helpful, farther is harmful, equal is neutral.
        after = folded[:a] + [w.casefold().replace("’", "'") for w in value.split()] + folded[b:]
        change = Levenshtein.distance(after, folded_gold) - distance
        return "helpful" if change < 0 else "harmful" if change > 0 else "neutral"

    return casing, boundary, sound


@functools.lru_cache(maxsize=8192)
def _anchors(heard, gold):
    return tuple(anchors(list(heard), list(gold)))


def build():
    # dev.correct realigns the same capture once per candidate edit. Memoize it for this pass.
    dev.anchors = lambda heard, gold: _anchors(tuple(heard), tuple(gold))
    rows = captures()
    teacher = Tokenizer.from_file(str(RUN / "tokenizer.json"))
    student = sentencepiece.SentencePieceProcessor(model_file=str(LOCAL / "english.model"))
    edges = set(vocabulary())
    table = read_table(TABLE)
    index = {name: i for i, name in enumerate(table)}
    packed, meta = [], []
    for row in rows:
        text = row["inlineText"]
        parts = list(spans(text, edges))
        heard = words(text)
        if len(parts) != len(heard):
            raise ValueError("Word mismatch " + row["id"])
        t = teacher.encode(text)
        s = student.encode(text, out_type="immutable_proto").pieces
        active = [not ellipsis(before(text, parts, i)) for i in range(len(parts))]
        bounds = {i for i in range(1, len(parts)) if before(text, parts, i).strip() in TERMINALS}
        matches = [m for m in matches_for(text, parts, table) if active[m[0]]]
        tp = teacher_endpoints(parts, *zip(*t.offsets[1:-1])) if parts else []
        sp = list(piece_ranges(student, s, parts))
        word_rows = [(a + 1, b + 1, c, d, 0 if i in bounds and active[i] else -1, 0 if active[i] else -1)
                     for i, ((a, b), (c, d)) in enumerate(zip(tp, sp))]
        sound_rows = [(a, b, index[key], 0) for a, b, key, _ in matches]
        casing_j, boundary_j, sound_j = oracle(row)
        # Precompute the verdict of every possible non-keep action.
        verdicts = {"boundary": {}, "casing": {}, "sound": {}}
        for i in range(len(parts)):
            if not active[i]:
                continue
            if i in bounds:
                for action in BOUNDARY[1:]:
                    edit = dict(fix="boundary", index=i, stop=i + 1, value=action)
                    full = correct(row, edit, underlying(row, edit))
                    verdicts["boundary"][i, action] = "full" if full else boundary_j(i, action)
            for action in CASING[1:]:
                if CASE[action](heard[i]) == heard[i]:
                    continue
                edit = dict(fix="casing", index=i, stop=i + 1, value=action)
                full = correct(row, edit, underlying(row, edit))
                verdict = "full" if full else casing_j(i, action)
                if verdict != "full" and action == "lowercase" and (i == 0 or i in bounds):
                    verdict = "unnecessary"
                verdicts["casing"][i, action] = verdict
        for a, b, key, choices in matches:
            for choice in choices:
                edit = dict(fix="sound", index=a, stop=b, value=choice)
                full = correct(row, edit, underlying(row, edit))
                verdicts["sound"][a, b, choice] = "full" if full else sound_j(a, b, choice)
        packed.append((t.ids, [p.id for p in s], word_rows, sound_rows))
        meta.append(dict(provider=row["provider"], id=row["id"], heard=heard, matches=matches,
                         verdicts=verdicts, errors=[(e["fix"], e.get("heard_count", 1),
                                                     e.get("intended_count", 1)) for e in row["errors"]]))
    # The state cache batches neighbors by the longest teacher input.
    order = sorted(range(len(packed)), key=lambda k: len(packed[k][0]))
    packed, meta = [packed[k] for k in order], [meta[k] for k in order]
    sizes = np.array([[len(f) for f in r] for r in packed], dtype=np.int64)
    arrays = [np.asarray([v for field in column for v in field], dtype=np.int32) for column in zip(*packed)]
    arrays[2] = arrays[2].reshape(-1, 6)
    arrays[3] = arrays[3].reshape(-1, 4)
    np.savez(PACKED, offsets=np.vstack([np.zeros(4, dtype=np.int64), sizes.cumsum(0)]),
             teacher=arrays[0], student=arrays[1], words=arrays[2], sound=arrays[3])
    META.write_bytes(pickle.dumps(meta))
    print(len(rows), int(sizes[:, 2].sum()), "words", int(sizes[:, 3].sum()), "spans")


def encode_states():
    import mlx.core as mx
    import mmbert
    w = {k: v.astype(mx.float16) for k, v in mmbert.weights().items()}
    mx.eval(w)
    shard = dict(sha256=PACKED.stem)
    mmbert.cache(w, shard)


if __name__ == "__main__":
    if digest(RUN / "tokenizer.json") != PINS["tokenizer.json"]:
        raise ValueError("Teacher tokenizer")
    build()
    encode_states()
