"""Label the shipping engines' real transcripts of training speech against their references.

Words inside recognition errors stay unlabeled.
"""
import argparse
from collections import Counter
import json
from pathlib import Path

import numpy as np

from alignment import anchors, gaps, words
import examples
from labels import CASE, TERMINALS, before, eligible
from phrases import spans


def normal(text):
    return text.replace("’", "'")


def action_for(word):
    if word.islower():
        return "lowercase"
    if word.isupper() and len(word) > 1:
        return "all_caps"
    if word == word.capitalize():
        return "capitalized"
    return None


def label(text, reference, edges, boundaries=True):
    parts = list(spans(text, edges))
    heard = [w for _, _, w in parts]
    if not parts or len(heard) != len(words(text)):
        return None, Counter(skipped=1)
    ref = words(reference)
    ref_gaps = gaps(reference)
    pairs = anchors(heard, ref)
    mapped = dict(pairs)
    stats = Counter()
    blocked = set()
    for (i0, j0), (i1, j1) in zip([(-1, -1), *pairs], [*pairs, (len(heard), len(ref))]):
        a, b, c, d = i0 + 1, i1, j0 + 1, j1
        blocked.update(range(a, b))
        if a < b and c < d:
            stats["substitutions"] += 1
    casing = []
    for i in range(len(parts)):
        value = None
        j = mapped.get(i)
        if j is not None and i not in blocked and eligible(text, parts, i):
            word, gold = normal(heard[i]), normal(ref[j])
            heard_start = i == 0 or before(text, parts, i).strip() in TERMINALS
            ref_start = j == 0 or any(mark in ref_gaps[j] for mark in TERMINALS)
            if word == gold:
                value = "keep"
            elif not ref_start and (not heard_start or i):
                # A false split's next word takes its reference case. Real starts stay
                # with the post-processor, and missing splits cannot be repaired here.
                value = action_for(gold)
            if value not in (None, "keep") and CASE[value](heard[i]) == heard[i]:
                value = None
            if value not in (None, "keep"):
                stats["casing_" + value] += 1
        casing.append(value)
    boundary = []
    if boundaries:
        for i in range(1, len(parts)):
            if before(text, parts, i).strip() not in TERMINALS:
                continue
            j, k = mapped.get(i), mapped.get(i - 1)
            if j is None or k is None or k != j - 1 or i in blocked or i - 1 in blocked:
                continue
            gap = ref_gaps[j].strip()
            if any(mark in gap for mark in TERMINALS):
                action = "keep"
            elif gap == "":
                action = "remove"
            elif gap == ",":
                action = "replace_with_comma"
            else:
                continue
            boundary.append((i, action))
            stats["boundary_" + action] += 1
    return dict(text=text, seams=[], boundary=sorted(boundary), casing=casing), stats


def pack(rows, path):
    encoded = sorted(map(examples.encode, rows), key=lambda row: len(row[0]))
    sizes = np.array([[len(field) for field in row] for row in encoded], dtype=np.int64)
    arrays = [np.asarray([v for field in column for v in field], dtype=np.int32) for column in zip(*encoded)]
    arrays[2] = arrays[2].reshape(-1, 6)
    np.savez(path, offsets=np.vstack([np.zeros(3, dtype=np.int64), sizes.cumsum(0)]),
             teacher=arrays[0], student=arrays[1], words=arrays[2])
    return int(sizes[:, 2].sum())


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("references", type=Path)
    parser.add_argument("out", type=Path, help="output stem; writes .npz, .jsonl and .entry.json")
    parser.add_argument("captures", type=Path, nargs="+")
    # Reference punctuation follows the transcribers' house style, which taught the teacher
    # false boundary edits on dev. Casing labels are kept.
    parser.add_argument("--no-boundary", action="store_true")
    parser.add_argument("--providers", default="whisper,parakeet")
    args = parser.parse_args()
    examples.load_inputs()
    edges = examples.edges
    references = {}
    for line in args.references.read_text().splitlines():
        row = json.loads(line)
        references[row["id"]] = row["text"]
    providers = set(args.providers.split(","))
    rows, totals = [], Counter()
    for folder in args.captures:
        for path in sorted(folder.glob("*.json")):
            for capture in json.loads(path.read_text()):
                provider = capture["provider"]
                if capture["split"] != "train" or provider not in providers:
                    continue
                row, stats = label(capture["inlineText"], references[capture["id"]], edges,
                                   not args.no_boundary)
                if not row:
                    continue
                totals.update({f"{provider}_{k}": v for k, v in stats.items()})
                rows.append(row)
    seen, unique = set(), []
    for row in rows:
        if row["text"] not in seen:
            seen.add(row["text"])
            unique.append(row)
    with args.out.with_suffix(".jsonl").open("w") as out:
        out.writelines(json.dumps(row) + "\n" for row in unique)
    heard = pack(unique, args.out.with_suffix(".npz"))
    entry = [dict(sha256=args.out.name, rows=len(unique), heard_words=heard)]
    args.out.with_suffix(".entry.json").write_text(json.dumps(entry))
    print(len(unique), "rows", heard, "words")
    print(json.dumps(dict(sorted(totals.items())), indent=0))
