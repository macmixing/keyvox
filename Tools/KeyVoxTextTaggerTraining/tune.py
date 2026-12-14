"""Measure paired FP32 and serialized W8A32 decisions, calibrating only on dev."""
import io
from pathlib import Path
import tempfile

import numpy as np
import sentencepiece
import torch

from dev import RUN, captures
from examples import BOUNDARY, CASING, LOCAL, TABLE, read_table
from alignment import ellipsis
from dataset import save
from export import matches_for
from index_table import vocabulary
from labels import before, TERMINALS
from phrases import spans
from reference import checkpoint, export, predict


def proposals(model, processor, edges, table, text):
    parts = list(spans(text, edges))
    if not parts:
        return [], np.empty((2, 0))
    active = [not ellipsis(before(text, parts, i)) for i in range(len(parts))]
    boundaries = [i for i in range(1, len(parts)) if before(text, parts, i).strip() in TERMINALS]
    matches = [item for item in matches_for(text, parts, table) if active[item[0]]]
    edits, logits, probabilities = [], [], []

    def collect(row, fix, index, stop, choices):
        if not active[index]:
            return
        probs = row.softmax(0)
        logits.extend(row.tolist())
        probabilities.extend(probs.tolist())
        confidence, action = probs.max(0)
        winner = action.item()
        if not winner or (probs == confidence).sum() != 1:
            return
        if fix == "sound":
            value = choices[winner-1]
        elif fix == "casing":
            value = CASING[winner]
        else:
            value = BOUNDARY[winner]
        edits.append(dict(fix=fix, index=index, stop=stop, value=value, score=confidence.item()))

    if callable(model):
        model(processor, text, parts, matches, boundaries, collect)
    else:
        predict(model, processor, text, parts, matches, boundaries, observe=collect)
    return edits, np.array([logits, probabilities])


def identity(edit):
    return tuple(edit[k] for k in ("fix", "index", "stop", "value"))


def limit(edit):
    if edit["fix"] == "boundary":
        return "boundary_remove" if edit["value"] == "remove" else "boundary_comma"
    return "sound_alike" if edit["fix"] == "sound" else "casing"


def selected(edits, limits):
    occupied, result = set(), []
    proposals = [e for e in edits if e["score"] > limits[limit(e)]]
    # Resolve spans first, retaining independent boundary proposals.
    scores = sorted({e["score"] for e in proposals if e["fix"] == "sound"}, reverse=True)
    for score in scores:
        group = [(e, set(range(e["index"], e["stop"]))) for e in proposals
                 if e["fix"] == "sound" and e["score"] == score]
        group = [(e, span) for e, span in group if not occupied & span]
        for edit, span in group:
            if not any(span & other for e, other in group if e is not edit):
                result.append(edit)
                occupied.update(span)
    result.extend(e for e in proposals if e["fix"] == "boundary" or
                  (e["fix"] == "casing" and e["index"] not in occupied))
    return sorted((e["fix"], e["index"], e["stop"], e["value"]) for e in result)


@torch.inference_mode()
def measure():
    torch.set_num_threads(1)
    rows = captures()
    processor = sentencepiece.SentencePieceProcessor(model_file=str(LOCAL/"english.model"))
    edges, table = set(vocabulary()), read_table(TABLE)
    fp = checkpoint(RUN/"student.npz")
    with tempfile.TemporaryDirectory(dir=RUN) as tmp:
        path = Path(tmp) / "tagger-v1.kvdt"
        quantized = export(path, io.BytesIO(), fp)
        if path.read_bytes() != (RUN.parent/"runtime"/path.name).read_bytes():
            raise ValueError("Reference differs from exported model")
    total, maximum, count = np.zeros(2), np.zeros(2), 0
    for row in rows:
        row["fp"], a = proposals(fp, processor, edges, table, row["inlineText"])
        row["w8"], b = proposals(quantized, processor, edges, table, row["inlineText"])
        delta = abs(a-b)
        maximum = np.maximum(maximum, delta.max(axis=1, initial=0))
        total += delta.sum(axis=1)
        count += delta.shape[1]
    report = dict(maximum=maximum.tolist(), mean=(total/count).tolist(), values=count,
                  utterances=len(rows))
    print(report)
    save(RUN/"quantization.json", report)
    save(RUN/"proposals.json", rows)


if __name__ == "__main__":
    measure()
