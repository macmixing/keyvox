"""Measure the emitted labels, independently of placement and sampling retries."""
from collections import Counter

from calibration import Budget
from labels import before
from phrases import spans


def measured(row, lexicon):
    parts = list(spans(row["text"], lexicon))
    cases = {i: v for i, v in enumerate(row["casing"]) if v and v != "keep"}
    boundaries = []
    for i, action in row["boundary"]:
        if action != "keep":
            gap = before(row["text"], parts, i)
            paired = cases.get(i) == "lowercase"
            if paired:
                del cases[i]
            if parts[i][2].islower():
                paired = None
            boundaries.append((action, "seam" if i in row["seams"] else "in_chunk", gap.strip(), paired))
    sounds = tuple((b-a, len(target.split())) for a, b, target in row["sound"])
    return Budget(tuple(boundaries), tuple(cases.values()), sounds)


def profile(batches):
    fixes, shapes, joint = Counter(), Counter(), Counter()
    for b in batches:
        counts = b.counts()
        joint["%d:%d:%d" % counts] += 1
        fixes.update(dict(zip(("boundary", "casing", "sound"), counts)))
        for action, location, mark, paired in b.boundaries:
            shapes.update([action, location, mark])
            if paired is None:
                shapes["raw_lower"] += 1
            if paired:
                shapes["lowercase"] += 1
        shapes.update(b.cases)
        shapes.update("%d:%d" % pair for pair in b.sounds)
    return dict(fixes=fixes, shapes=shapes, joint=joint)


def shifted(row):
    for a, b, target in row["sound"]:
        if len(target.split()) == b-a:
            continue
        edits = sum(start >= b for start, _, _ in row["sound"])
        edits += sum(i >= b and v != "keep" for i, v in row["boundary"])
        edits += sum(v not in (None, "keep") for v in row["casing"][b:])
        if edits >= 2:
            return True
    return False
