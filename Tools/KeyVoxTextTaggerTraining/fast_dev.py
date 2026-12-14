"""Score teacher or student checkpoints on packed English dev in one batched pass."""
import argparse
from collections import Counter, defaultdict
import json
import pickle
from pathlib import Path
import time

import mlx.core as mx
import numpy as np

from batches import Alternatives, batch, batches
from examples import BOUNDARY, CASING, RUN
import fit
import student

PACKED = RUN / "dev-packed.npz"
STATES = RUN / "dev-packed.npy"
META = RUN / "dev-packed.pkl"
FIXES = ("boundary", "casing", "sound")
PROVIDERS = ("whisper", "parakeet")
HARM = 4


class DevAlternatives(Alternatives):
    """Only the table rows that dev spans can reach, re-indexed from zero."""

    def __init__(self, rows):
        import functools
        import sentencepiece
        from dataset import LOCAL, TABLE
        from examples import read_table
        from table import LIMIT
        table = list(read_table(TABLE).items())
        self.sound_weights = np.ones((len(rows), LIMIT + 1), dtype=np.float32)
        vocab = {}
        self.lookup = np.zeros((len(rows), LIMIT + 1), dtype=np.int32)
        for i, row in enumerate(rows):
            heard, choices = table[row]
            for j, name in enumerate([heard, *choices]):
                self.lookup[i, j] = vocab.setdefault(name, len(vocab) + 1)
        processor = sentencepiece.SentencePieceProcessor(model_file=str(LOCAL / "english.model"))
        encode = functools.lru_cache(None)(processor.encode)
        tokens, scales, offsets = [], [], [0, 0]
        for name in vocab:
            for i, word in enumerate(reversed(name.split())):
                for j, piece in enumerate(reversed(encode(word))):
                    tokens.append(piece)
                    scales.append(0.75**i * 0.5**j)
            offsets.append(len(tokens))
        self.offsets = np.array(offsets, dtype=np.int32)
        self.tokens = np.array(tokens, dtype=np.int32)
        self.scales = np.array(scales, dtype=np.float32)


class DevSet:
    def __init__(self, teacher=True, student_=True):
        with np.load(PACKED) as file:
            self.data = dict(file)
        rows, inverse = np.unique(self.data["sound"][:, 2], return_inverse=True)
        self.data["sound"] = self.data["sound"].copy()
        self.data["sound"][:, 2] = inverse
        self.alternatives = DevAlternatives(rows)
        if teacher:
            self.data["states"] = np.load(STATES)
        self.data["soft_words"] = np.zeros((len(self.data["words"]), 7), np.float16)
        self.data["soft_spans"] = np.zeros((len(self.data["sound"]), 9), np.float16)
        self.meta = pickle.loads(META.read_bytes())
        self.order = list(batches(self.data["offsets"], 6144))

    def logits(self, w, stage):
        words = np.zeros((len(self.data["words"]), 7), np.float32)
        spans = np.full((len(self.data["sound"]), 9), -1e4, np.float32)
        forward = fit.teacher if stage == "teacher" else student.forward
        for a, b in self.order:
            inputs, word_slice, span_slice = batch(self.data, a, b, self.alternatives, teacher=stage == "teacher")
            boundary, casing, sound = forward(w, inputs)
            mx.eval(boundary, casing, sound)
            words[word_slice] = np.array(mx.concatenate([boundary, casing], axis=-1))
            spans[span_slice] = np.array(sound)
        return words, spans

    def proposals(self, words, spans):
        """Per-head winning edits, mirroring tune.proposals and the curve's span resolution."""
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
        sw, sc, su = decide(spans)
        for r, meta in enumerate(self.meta):
            w0, w1 = offsets[r, 2], offsets[r + 1, 2]
            s0 = offsets[r, 3]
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
            sound = []
            for j, (a, b, _, choices) in enumerate(meta["matches"]):
                k = s0 + j
                if sw[k] and su[k]:
                    choice = choices[sw[k] - 1]
                    sound.append(("sound", a, b, choice, float(sc[k]), meta["verdicts"]["sound"][a, b, choice]))
            occupied = set()
            for score in sorted({e[4] for e in sound}, reverse=True):
                group = [(e, set(range(e[1], e[2]))) for e in sound if e[4] == score]
                group = [(e, s) for e, s in group if not occupied & s]
                for e, s in group:
                    if not any(s & o for f, o in group if f is not e):
                        edits.append(e)
                        occupied.update(s)
            result.append(edits)
        return result

    def errors(self):
        counts = Counter()
        for meta in self.meta:
            for fix, *_ in meta["errors"]:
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
        m = metrics(dev, dev.proposals(*dev.logits(w, args.stage)))
        results[str(path)] = m
        print(summary(path.stem, m), f"({time.monotonic()-start:.1f}s)", flush=True)
    if args.json:
        args.json.write_text(json.dumps(results, indent=1))
