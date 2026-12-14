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
    return Budget(tuple(boundaries), tuple(cases.values()))


def profile(batches):
    fixes, shapes, joint = Counter(), Counter(), Counter()
    for b in batches:
        counts = b.counts()
        joint["%d:%d" % counts] += 1
        fixes.update(dict(zip(("boundary", "casing"), counts)))
        for action, location, mark, paired in b.boundaries:
            shapes.update([action, location, mark])
            if paired is None:
                shapes["raw_lower"] += 1
            if paired:
                shapes["lowercase"] += 1
        shapes.update(b.cases)
    return dict(fixes=fixes, shapes=shapes, joint=joint)
