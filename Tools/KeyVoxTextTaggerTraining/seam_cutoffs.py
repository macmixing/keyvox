"""Choose the per-engine join cutoffs and the lowercase cutoff on the frozen dev captures.

Scores come from the serialized W8A32 reference that the Swift runtime reproduces, so a cutoff separates
the scores dictation actually computes. A join removes a sentence break where the engine's chunks met,
scored as P(remove) + P(comma). A join is correct when its verdict is full or helpful, or when the comma
at that break would be a full fix, and the lowercasing of the next word that dictation adds after a
join does not undo a reference capital. Harmful, neutral and unnecessary edits count as wrong.

The tagger cutoff applies to dictations without seam re-decodes and is chosen on every chunk join. The
redecode cutoff applies to chunk joins whose re-decode joined the sentences, read from a Swift replay
with the recorded re-decodes; a join the re-decode did not confirm keeps its mark. Lowercase proposals
cover every word the runtime may lowercase and use the same verdicts, where lowercasing the first word
of a sentence counts as unnecessary.

For each target precision, cross-validation by clip picks on the other folds the lowest score whose
strictly higher proposals reach the target and scores the held-out fold. Of the targets whose held-out
precision reaches the bar, the one with the most held-out correct edits is used. The shipped cutoff
repeats the choice on all of dev and sits halfway to the next higher proposal. An edit without a
qualifying cutoff gets 1.0, which turns it off."""
import argparse
import hashlib
import io
import json
from pathlib import Path
import pickle
import tempfile

import numpy as np
import sentencepiece
import torch

from examples import BOUNDARY, CASING, RUN
from dataset import LOCAL, save
from dev import captures, key
from dev_inputs import META, PACKED, oracle
from index_table import vocabulary
from labels import TERMINALS, before
from phrases import spans
from reference import checkpoint as trained, export, predict
from alignment import words

ENGINES = ("whisper", "parakeet")


def chunk_joins(row):
    text = row["paragraphsText"].encode("utf-16-le")
    return {len(words(text[:offset*2].decode("utf-16-le"))) for offset in row["seamOffsetsUTF16"]}


def lowered_after_joins(replay):
    # TaggerReplay output with every chunk join joined: the words dictation lowercases after a join.
    return {(o["provider"], o["id"], e["index"]) for o in json.loads(replay.read_text())
            for e in o["edits"] if e["fix"] == "casing" and e["value"] == "lowercase"}


@torch.inference_mode()
def runtime_scores(checkpoint, rows):
    processor = sentencepiece.SentencePieceProcessor(model_file=str(LOCAL / "english.model"))
    edges = set(vocabulary())
    with tempfile.TemporaryDirectory() as folder:
        model = export(Path(folder) / "tagger-v1.kvdt", io.BytesIO(), trained(checkpoint))
    scores = {}
    for name, row in rows.items():
        text = row["inlineText"]
        parts = list(spans(text, edges))
        boundaries = [i for i in range(1, len(parts)) if before(text, parts, i).strip() in TERMINALS]
        heads = dict(boundary={}, casing={})
        predict(model, processor, text, parts, boundaries,
                observe=lambda logit, fix, i: heads[fix].__setitem__(i, logit.softmax(0).tolist()))
        scores[name] = heads
    return scores


def proposals(checkpoint, adjudicated, lowered):
    rows = {key(row): row for row in captures()}
    scores = runtime_scores(checkpoint, rows)
    remove, comma = BOUNDARY.index("remove"), BOUNDARY.index("replace_with_comma")
    lower = CASING.index("lowercase")
    with np.load(PACKED) as packed:
        offsets, labels = packed["offsets"], packed["words"][:, 4:]
    for r, meta in enumerate(pickle.loads(META.read_bytes())):
        name = meta["provider"], meta["id"]
        start, seams, heads = offsets[r, 2], chunk_joins(rows[name]), scores[name]
        for i in range(offsets[r+1, 2] - start):
            k = start + i
            if labels[k, 0] == 0 and i in seams:
                verdicts = meta["verdicts"]["boundary"]
                verdict = adjudicated.get("|".join((*name, str(i))), verdicts.get((i, "remove")))
                ok = verdict in ("full", "helpful", "correct") or verdicts.get((i, "replace_with_comma")) == "full"
                if (*name, i) in lowered:
                    ok = ok and oracle(rows[name])[0](i, "lowercase") != "harmful"
                yield "join", meta, i, heads["boundary"][i][remove] + heads["boundary"][i][comma], ok
            if labels[k, 1] == 0:
                verdict = meta["verdicts"]["casing"].get((i, "lowercase"))
                if verdict is not None:
                    yield "lowercase", meta, i, heads["casing"][i][lower], verdict in ("full", "helpful")


def counts(items, cutoff):
    chosen = [ok for score, ok in items if score > cutoff]
    return sum(chosen), len(chosen)


def lowest(items, target, minimum):
    for cutoff in sorted({score for score, _ in items} | {0.0}):
        correct, total = counts(items, cutoff)
        if total >= minimum and correct >= target * total:
            return cutoff
    return None


def shipped(items, cutoff):
    if cutoff is None:
        return 1.0
    above = min((score for score, _ in items if score > cutoff), default=1.0)
    return round((cutoff + above) / 2, 6)


def joined_words(replay):
    """Chunk joins a TaggerReplay output joined."""
    return {(o["provider"], o["id"], e["index"]) for o in json.loads(replay.read_text())
            for e in o["edits"] if e["fix"] == "boundary"}


def held_out(pool, target, minimum, folds):
    correct = wrong = 0
    for fold in range(folds):
        cutoff = lowest([(s, ok) for f, s, ok in pool if f != fold], target, minimum)
        if cutoff is not None:
            c, n = counts([(s, ok) for f, s, ok in pool if f == fold], cutoff)
            correct, wrong = correct + c, wrong + n - c
    return correct, wrong


def choose(name, pool, args):
    """Cutoff at the target with the most held-out correct edits whose held-out precision reaches the bar."""
    should = sum(ok for _, _, ok in pool)
    best = None
    for target in sorted(args.targets):
        correct, wrong = held_out(pool, target, args.min, args.folds)
        precision = correct / max(correct + wrong, 1)
        print(f"  {name} target {target}: held-out correct {correct} wrong {wrong} "
              f"precision {precision:.3f} recall {correct / max(should, 1):.3f} of {should}")
        if correct and precision >= args.bar and (best is None or correct > best[0]):
            best = correct, target
    cutoff = None if best is None else lowest([(s, ok) for _, s, ok in pool], best[1], args.min)
    print(f"  {name} cutoff {shipped([(s, ok) for _, s, ok in pool], cutoff)}")
    return shipped([(s, ok) for _, s, ok in pool], cutoff)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--checkpoint", type=Path, default=RUN / "student.npz")
    parser.add_argument("--adjudicated", type=Path,
                        help="Blind majority verdicts for neutral joins: {'provider|id|word': 'correct' or 'wrong'}")
    parser.add_argument("--joined-replay", type=Path, required=True,
                        help="TaggerReplay output on dev with every join cutoff at 0 and lowercase at 1")
    parser.add_argument("--redecode-replay", type=Path, required=True,
                        help="TaggerReplay output with tagger cutoffs at 1 and redecode cutoffs at 0")
    parser.add_argument("--targets", type=float, nargs="+", default=[0.95, 0.96, 0.97, 0.98, 0.99])
    parser.add_argument("--bar", type=float, default=0.95)
    parser.add_argument("--min", type=int, default=10)
    parser.add_argument("--folds", type=int, default=5)
    args = parser.parse_args()
    adjudicated = json.loads(args.adjudicated.read_text()) if args.adjudicated else {}
    lowered = lowered_after_joins(args.joined_replay)
    redecoded = joined_words(args.redecode_replay)
    items = {}
    for edit, meta, i, score, ok in proposals(args.checkpoint, adjudicated, lowered):
        fold = int(hashlib.sha256(meta["id"].encode()).hexdigest(), 16) % args.folds
        groups = ["lowercase"] if edit == "lowercase" else (
            ["tagger", "redecode"] if (meta["provider"], meta["id"], i) in redecoded else ["tagger"])
        for group in groups:
            items.setdefault((group, meta["provider"]), []).append((fold, score, ok))
    limits = dict(join={})
    for engine in ENGINES:
        print(f"join {engine}:")
        cutoffs = {group: choose(group, items.get((group, engine), []), args) for group in ("tagger", "redecode")}
        if min(cutoffs.values()) < 1:
            limits["join"][engine] = cutoffs
    lowercase = [choose(f"lowercase {engine}", items.get(("lowercase", engine), []), args) for engine in ENGINES]
    limits["lowercase"] = max(lowercase)
    save(RUN / "thresholds.json", limits)
    print(limits)


if __name__ == "__main__":
    main()
