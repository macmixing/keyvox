"""A checkpoint's boundary and casing proposals for one transcript."""
import numpy as np

from examples import BOUNDARY, CASING
from alignment import ellipsis
from labels import before, TERMINALS
from phrases import spans
from trained_heads import predict


def proposals(model, processor, edges, text):
    parts = list(spans(text, edges))
    if not parts:
        return [], np.empty((2, 0))
    active = [not ellipsis(before(text, parts, i)) for i in range(len(parts))]
    boundaries = [i for i in range(1, len(parts)) if before(text, parts, i).strip() in TERMINALS]
    edits, logits, probabilities = [], [], []

    def collect(row, fix, index):
        if not active[index]:
            return
        probs = row.softmax(0)
        logits.extend(row.tolist())
        probabilities.extend(probs.tolist())
        confidence, action = probs.max(0)
        winner = action.item()
        if not winner or (probs == confidence).sum() != 1:
            return
        value = CASING[winner] if fix == "casing" else BOUNDARY[winner]
        edits.append(dict(fix=fix, index=index, stop=index+1, value=value, score=confidence.item()))

    if callable(model):
        model(processor, text, parts, boundaries, collect)
    else:
        predict(model, processor, text, parts, boundaries, collect)
    return edits, np.array([logits, probabilities])


def identity(edit):
    return tuple(edit[k] for k in ("fix", "index", "stop", "value"))


def limit(edit):
    if edit["fix"] == "boundary":
        return "boundary_remove" if edit["value"] == "remove" else "boundary_comma"
    return edit["fix"]


def selected(edits, limits):
    return sorted(identity(e) for e in edits if e["score"] > limits[limit(e)])
