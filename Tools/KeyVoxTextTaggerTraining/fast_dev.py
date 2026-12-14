"""Score teacher or student checkpoints on packed English dev in one batched pass."""
import argparse
from collections import Counter, defaultdict
import json
import pickle
from pathlib import Path
import time

import mlx.core as mx
import numpy as np

from batches import batch, batches
from examples import BOUNDARY, CASING, RUN
import fit
from labels import FIXES
import student

PACKED = RUN / "dev-packed.npz"
STATES = RUN / "dev-packed.npy"
META = RUN / "dev-packed.pkl"
PROVIDERS = ("whisper", "parakeet")
HARM = 4


class DevSet:
    def __init__(self, teacher=True, student_=True):
        with np.load(PACKED) as file:
            self.data = dict(file)
        if teacher:
            self.data["states"] = np.load(STATES)
        self.data["soft_words"] = np.zeros((len(self.data["words"]), 7), np.float16)
        self.meta = pickle.loads(META.read_bytes())
        self.order = list(batches(self.data["offsets"], 6144))

    def logits(self, w, stage):
        words = np.zeros((len(self.data["words"]), 7), np.float32)
        forward = fit.teacher if stage == "teacher" else student.forward
        for a, b in self.order:
            inputs, word_slice = batch(self.data, a, b, teacher=stage == "teacher")
            boundary, casing = forward(w, inputs)
            mx.eval(boundary, casing)
            words[word_slice] = np.array(mx.concatenate([boundary, casing], axis=-1))
        return words

    def proposals(self, words):
        """Per-head winning edits, mirroring tune.proposals."""
        offsets = self.data["offsets"]
        labels = self.data["words"][:, 4:]
        result = []

        def decide(logit):
            z = logit - logit.max(-1, keepdims=True)
            p = np.exp(z)
            p /= p.sum(-1, keepdims=True)
            conf = p.max(-1)
            win = p.argmax(-1)
            unique = (p == conf[..., None]).sum(-1) == 1
            return win, conf, unique

        bw, bc, bu = decide(words[:, :3])
        cw, cc, cu = decide(words[:, 3:])
        for r, meta in enumerate(self.meta):
            w0, w1 = offsets[r, 2], offsets[r + 1, 2]
            edits = []
            for i in range(w1 - w0):
                k = w0 + i
                if labels[k, 0] == 0 and bw[k] and bu[k]:
                    action = BOUNDARY[bw[k]]
                    edits.append(("boundary", i, i + 1, action, float(bc[k]), meta["verdicts"]["boundary"][i, action]))
                if labels[k, 1] == 0 and cw[k] and cu[k]:
                    action = CASING[cw[k]]
                    verdict = meta["verdicts"]["casing"].get((i, action))
                    if verdict is not None and action == "lowercase" and (i == 0 or labels[k, 0] == 0):
                        # Sentence capitalization restores the word unless a boundary
                        # edit also joins it. That repair belongs to the boundary.
                        verdict = "unnecessary"
                    if verdict is not None:
                        edits.append(("casing", i, i + 1, action, float(cc[k]), verdict))
            result.append(edits)
        return result

    def errors(self):
        counts = Counter()
        for meta in self.meta:
            for fix in meta["errors"]:
                counts[meta["provider"], fix] += 1
        return counts


def bar(points, providers=PROVIDERS):
    """Largest full-fix total at one shared cutoff with at most one harm per HARM fixes per provider."""
    thresholds = sorted({0.0} | {s for p in providers for s, _ in points[p]})
    best = None
    arrays = {p: (np.array([s for s, _ in points[p]]), np.array([v for _, v in points[p]])) for p in providers}
    for t in thresholds:
        counts = {}
        ok = True
        for p in providers:
            scores, verdicts = arrays[p]
            kept = verdicts[scores > t] if len(scores) else verdicts
            c = Counter(kept.tolist())
            counts[p] = c
            # Half of the neutral oracle verdicts were harmful in the shipped model's audit.
            if c["full"] == 0 or c["full"] < HARM * (c["harmful"] + 0.5 * c["neutral"]):
                ok = False
        if ok:
            total = sum(c["full"] for c in counts.values())
            if best is None or total > best[0]:
                best = (total, t, counts)
    if best is None:
        return dict(total=0, threshold=None)
    total, t, counts = best
    return dict(total=total, threshold=round(t, 6), **{p: dict(counts[p]) for p in providers})


def metrics(dev, proposals):
    errors = dev.errors()
    points = defaultdict(lambda: defaultdict(list))
    for meta, edits in zip(dev.meta, proposals):
        for fix, _, _, _, score, verdict in edits:
            points[fix][meta["provider"]].append((score, verdict))
    out = {}
    for fix in FIXES:
        aps = {}
        for p in PROVIDERS:
            values = sorted(points[fix][p], key=lambda x: -x[0])
            total = errors[p, fix]
            hits = count = 0
            ap = 0.0
            buckets = defaultdict(list)
            for s, v in values:
                buckets[s].append(v == "full")
            for s in sorted(buckets, reverse=True):
                hits += sum(buckets[s])
                count += len(buckets[s])
                ap += sum(buckets[s]) * hits / count / total
            aps[p] = ap
        out[fix] = dict(ap=aps, bar=bar(points[fix]), errors={p: errors[p, fix] for p in PROVIDERS})
    out["macro_ap"] = float(np.mean([out[f]["ap"][p] for f in FIXES for p in PROVIDERS]))
    out["bar_total"] = sum(out[f]["bar"]["total"] for f in FIXES)
    return out


def summary(name, m):
    parts = [f"{name}: AP {100*m['macro_ap']:.2f}"]
    for fix in FIXES:
        b = m[fix]["bar"]
        detail = " ".join(f"{p[0]}{b[p].get('full', 0)}/{b[p].get('harmful', 0)}+{b[p].get('neutral', 0)}n"
                          for p in PROVIDERS if p in b)
        aps = "/".join(f"{100*m[fix]['ap'][p]:.2f}" for p in PROVIDERS)
        parts.append(f"{fix} ap {aps} bar {b['total']} [{detail}] t={b['threshold']}")
    return " | ".join(parts)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stage", choices=["teacher", "student"])
    parser.add_argument("checkpoints", nargs="+", type=Path)
    parser.add_argument("--json", type=Path)
    args = parser.parse_args()
    mx.set_cache_limit(512 * 1024**2)
    start = time.monotonic()
    dev = DevSet(teacher=args.stage == "teacher")
    print("load", round(time.monotonic() - start, 1), "s", flush=True)
    results = {}
    for path in args.checkpoints:
        start = time.monotonic()
        w = dict(mx.load(str(path)))
        m = metrics(dev, dev.proposals(dev.logits(w, args.stage)))
        results[str(path)] = m
        print(summary(path.stem, m), f"({time.monotonic()-start:.1f}s)", flush=True)
    if args.json:
        args.json.write_text(json.dumps(results, indent=1))
