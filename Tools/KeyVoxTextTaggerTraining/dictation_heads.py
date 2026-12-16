"""Fit the two output heads on real dictation: sentence periods the speaker did not mean and stray capitals
inside a sentence.

The encoder stays frozen. Examples come from KeyVoxEvalRunner captures, the text dictation hands to the
tagger, and every one is labeled from the human reference. A period label that calls for an edit counts
only where the open model of `open_model_likelihood.py` backs it; elsewhere the period teaches the head to
keep it. The cut-offs come from dev speakers the heads never trained on, scored against their references
under exact W8A32 quantization. A head whose edits are not right often enough on every kind of dev speech
gets a cut-off of one and edits nothing."""
import argparse
from collections import defaultdict
import io
import json
import os
from pathlib import Path
import tempfile

import numpy as np

from dataset import LOCAL, save
from cut_off import cutoff
from dictation_examples import KEEP, read
from layer_fit import edit_scores, fit, merged
from reference import BOUNDARY_HIDDEN, CASING_HIDDEN, HEAD_LAYERS, checkpoint, export

RUN = LOCAL.parent / "phase5"
# A period label that calls for an edit is trusted when the open model finds a joined reading this much
# likelier than the period, in log-likelihood averaged over both readings. One reading counts up to the cap.
BACKING, BACKING_CAP = 5.0, 12.0
# Within one kind of dev speech alone, the source its speakers are named by, at least this share of a head's
# edits must be right. Read sentences then cannot carry a head that is wrong on spontaneous speech.
FLOOR = 0.8
# How each head is fitted: its classes, hidden width, the layers averaged into it, batch size, the name of its
# cut-off and the share of its edits that must be right on dev speakers.
HEADS = dict(
    boundary=dict(classes=3, hidden=BOUNDARY_HIDDEN, parts=2, batch=512, limit="wrong_period", target=0.85),
    casing=dict(classes=2, hidden=CASING_HIDDEN, parts=2, batch=256, limit="stray_capital", target=0.9),
)


def frozen_encoder(path):
    """The student's encoder under W8A32 quantization, behind empty heads."""
    with tempfile.TemporaryDirectory() as folder:
        empty = Path(folder) / "heads.npz"
        np.savez(empty, **{name: np.zeros(shape, dtype=np.float32) for name, shape in HEAD_LAYERS.items()})
        return export(Path(folder) / "tagger-v1.kvdt", io.BytesIO(), checkpoint(path, empty))


def backing(files):
    """How much likelier the open model finds each checked period joined than kept."""
    found = defaultdict(list)
    for path in files:
        for name, scores in json.loads(path.read_text()).items():
            engine, clip, word, _ = name.split("|")
            gains = found[engine, clip, int(word)]
            if scores:
                gains.append(min(max(max(scores[1:]) - scores[0], -BACKING_CAP), BACKING_CAP))
    return {place: sum(gains) / len(gains) if gains else -BACKING_CAP for place, gains in found.items()}


def backed(examples, gains):
    """The periods with every edit label the open model does not back turned into a keep."""
    labels = examples.labels.copy()
    for row in np.flatnonzero(labels != KEEP):
        place = examples.engines[row], examples.clips[row], int(examples.words[row])
        if place not in gains:
            raise ValueError(f"No label check covers {place}")
        if gains[place] < BACKING:
            labels[row] = KEEP
    return examples._replace(labels=labels)


def fit_head(examples, classes, hidden, parts, batch, **_):
    return merged([fit(examples, classes, hidden // parts, batch, seed) for seed in range(parts)])


def choose(examples, scores, target):
    """The cut-off that reaches the target over both engines and the floor within each kind of speech, and what
    it does on each."""
    wrong = examples.labels != KEEP
    sources = np.array([speaker.split(":")[0] for speaker in examples.speakers])
    limit = round(cutoff(scores, wrong, sources, target, FLOOR), 6)
    for engine in np.unique(examples.engines):
        for source in ("all", *np.unique(sources)):
            rows = (examples.engines == engine) & ((sources == source) | (source == "all"))
            edited = rows & (scores > limit)
            right, harmful = int((edited & wrong).sum()), int((edited & ~wrong).sum())
            print(f"  {engine} {source}: right {right} wrong {harmful}, correct {right / max(right + harmful, 1):.1%}, "
                  f"share fixed {right / max(int((rows & wrong).sum()), 1):.1%} of {int((rows & wrong).sum())}")
    print(f"  cut-off {limit}")
    return limit


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--checkpoint", type=Path, default=RUN / "student.npz")
    pair = dict(type=Path, nargs=2, required=True, metavar=("CAPTURES", "REFERENCES"), action="append")
    parser.add_argument("--train", **pair, help="Captures to train on; repeat to pool sources")
    parser.add_argument("--dev", **pair, help="Captures of other speakers, which set the cut-offs")
    parser.add_argument("--checks", type=Path, nargs="+", required=True,
                        help="Scores from open_model_likelihood.py for the training captures")
    parser.add_argument("--workers", type=int, default=os.cpu_count())
    parser.add_argument("--out", type=Path, default=RUN, help="Folder for dictation-heads.npz and thresholds.json")
    args = parser.parse_args()

    encoder = frozen_encoder(args.checkpoint)
    train = dict(zip(HEADS, read(encoder, args.train, args.workers), strict=True))
    train["boundary"] = backed(train["boundary"], backing(args.checks))
    dev = dict(zip(HEADS, read(encoder, args.dev, args.workers), strict=True))
    if set(train["boundary"].speakers) & set(dev["boundary"].speakers):
        raise ValueError("A dev speaker is in the training captures")
    layers, limits = {}, {}
    for name, head in HEADS.items():
        edits = int((train[name].labels != KEEP).sum())
        print(f"{head['limit']}: {len(train[name].labels)} examples, {edits} call for an edit", flush=True)
        fitted = fit_head(train[name], **head)
        limits[head["limit"]] = choose(dev[name], edit_scores(dev[name], fitted), head["target"])
        for suffix, layer in zip(("", "_up", "_down"), fitted, strict=True):
            layers[name + suffix] = layer.numpy()
    args.out.mkdir(parents=True, exist_ok=True)
    np.savez(args.out / "dictation-heads.npz", **layers)
    save(args.out / "thresholds.json", limits)


if __name__ == "__main__":
    main()
