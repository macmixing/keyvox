"""Label the shipping engines' real transcripts of training speech against their references.

Only spans the pinned table can repair become sound-alike positives. Correctly heard table
spans become keep examples. Words inside other recognition errors stay unlabeled.
"""
import argparse
from collections import Counter
import json
import re
from pathlib import Path

import numpy as np

from alignment import anchors, gaps, words
import examples
from export import matches_for
from labels import CASE, TERMINALS, before, eligible, labelable
from phrases import spans


def normal(text):
    return text.replace("’", "'")


# Orthographic dialect classes. References follow one house style, so a pair that
# differs only by these classes is a spelling convention, not a recognition error.
STYLE = [("isation", "ization"), ("ise", "ize"), ("yse", "yze"), ("our", "or"), ("tre", "ter"),
         ("ogue", "og"), ("lled", "led"), ("lling", "ling"), ("mme", "m"), ("ence", "ense"),
         ("ae", "e"), ("oe", "e")]


# A dialect class changes a suffix or inner syllable, so it needs a stem before it.
# Shorter words such as "four" and "for" are distinct words, not spellings.
STEM = 3


def letters(text):
    """Letters, digits and apostrophes, so spacing and hyphenation fall away."""
    return "".join(ch for ch in normal(text).casefold() if ch.isalnum() or ch == "'")


def styled(text):
    value = letters(text)
    for old, new in STYLE:
        value = re.sub(rf"(?<=[^\W_]{{{STEM}}}){old}", new, value)
    return value


def contraction(short, long):
    """One word against its expansion: the part before the apostrophe is the first word,
    or the first word plus the second word's initial, and the clitic ends the second word."""
    if len(short) != 1 or len(long) != 2 or normal(short[0]).count("'") != 1:
        return False
    stem, clitic = normal(short[0]).casefold().split("'")
    first, second = (w.casefold() for w in long)
    return bool(clitic) and len(clitic) < len(second) and second.endswith(clitic) and (
        stem == first or stem == first + second[0])


def convention(heard, target):
    """Spacing, hyphenation, dialect spelling or a contraction against its expansion."""
    if letters(heard) == letters(target) or styled(heard) == styled(target):
        return True
    short, long = sorted((heard.split(), target.split()), key=len)
    return contraction(short, long)


def action_for(word):
    if word.islower():
        return "lowercase"
    if word.isupper() and len(word) > 1:
        return "all_caps"
    if word == word.capitalize():
        return "capitalized"
    return None


def label(text, reference, table, edges, sound_only=False, boundaries=True):
    parts = list(spans(text, edges))
    heard = [w for _, _, w in parts]
    if not parts or len(heard) != len(words(text)):
        return None, Counter(skipped=1), set()
    ref = words(reference)
    ref_gaps = gaps(reference)
    pairs = anchors(heard, ref)
    mapped = dict(pairs)
    stats = Counter()
    blocked, positives = set(), []
    for (i0, j0), (i1, j1) in zip([(-1, -1), *pairs], [*pairs, (len(heard), len(ref))]):
        a, b, c, d = i0 + 1, i1, j0 + 1, j1
        if a == b:
            continue
        blocked.update(range(a, b))
        if c == d:
            continue
        stats["substitutions"] += 1
        if any(before(text, parts, i) != " " for i in range(a + 1, b)):
            continue
        choices = table.get(normal(text[parts[a][0]:parts[b - 1][1]]), ())
        target = normal(" ".join(ref[c:d]))
        exact = [x for x in choices if normal(x) == target]
        folded = [x for x in choices if normal(x).casefold() == target.casefold()
                  and x[:1].isupper() == heard[a][:1].isupper()]
        chosen = (exact or folded or [None])[0]
        if chosen and convention(" ".join(heard[a:b]), chosen):
            stats["convention"] += 1
            continue
        if chosen and all(labelable(text, parts, i) for i in range(a, b)):
            positives.append([a, b, chosen, c, d])
            stats["positive"] += 1
            stats[f"positive_{b - a}_{len(chosen.split())}"] += 1
    casing = []
    for i in range(len(parts)):
        value = None
        j = mapped.get(i)
        if j is not None and i not in blocked and eligible(text, parts, i) and not sound_only:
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
    if boundaries and not sound_only:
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
    keep = []
    for a, b, key, _ in matches_for(text, parts, table):
        span = range(a, b)
        if any(i in blocked or i not in mapped for i in span):
            continue
        if any(mapped[i + 1] != mapped[i] + 1 for i in range(a, b - 1)):
            continue
        if all(labelable(text, parts, i) for i in span):
            keep.append([a, b])
    stats["keep"] += len(keep)
    return dict(text=text, seams=[], boundary=sorted(boundary), casing=casing, sound=positives,
                keep_original=keep), stats, set(mapped.values())


def pack(rows, path):
    encoded = sorted(map(examples.encode, rows), key=lambda row: len(row[0]))
    sizes = np.array([[len(field) for field in row] for row in encoded], dtype=np.int64)
    arrays = [np.asarray([v for field in column for v in field], dtype=np.int32) for column in zip(*encoded)]
    arrays[2] = arrays[2].reshape(-1, 6)
    arrays[3] = arrays[3].reshape(-1, 4)
    np.savez(path, offsets=np.vstack([np.zeros(4, dtype=np.int64), sizes.cumsum(0)]),
             teacher=arrays[0], student=arrays[1], words=arrays[2], sound=arrays[3])
    return int(sizes[:, 2].sum())


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("references", type=Path)
    parser.add_argument("out", type=Path, help="output stem; writes .npz, .jsonl and .entry.json")
    parser.add_argument("captures", type=Path, nargs="+")
    parser.add_argument("--sound-only", action="store_true")
    # Reference punctuation follows the transcribers' house style, which taught the teacher
    # false boundary edits on dev. Casing and sound-alike labels are kept.
    parser.add_argument("--no-boundary", action="store_true")
    parser.add_argument("--providers", default="whisper,parakeet")
    args = parser.parse_args()
    examples.load_inputs()
    table, edges = examples.read_table(examples.TABLE), examples.edges
    references = {}
    for line in args.references.read_text().splitlines():
        row = json.loads(line)
        references[row["id"]] = row["text"]
    providers = set(args.providers.split(","))
    rows, totals = [], Counter()
    for folder in args.captures:
        for path in sorted(folder.glob("*.json")):
            labeled = {}
            for capture in json.loads(path.read_text()):
                if capture["split"] != "train":
                    continue
                labeled[capture["provider"]] = label(capture["inlineText"], references[capture["id"]],
                                                     table, edges, args.sound_only, not args.no_boundary)
            for provider, (row, stats, _) in labeled.items():
                if provider not in providers or not row:
                    continue
                # Keep a repair only when the other engine heard that stretch as the
                # reference has it, so an edited reference cannot pose as an error.
                others = [m for p, (_, _, m) in labeled.items() if p != provider]
                confirmed = [s[:3] for s in row["sound"]
                             if others and all(j in others[0] for j in range(s[3], s[4]))]
                stats["confirmed"] += len(confirmed)
                row["sound"] = confirmed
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
