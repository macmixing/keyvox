"""Short teacher or student runs on shard subsets, scored on packed dev in seconds."""
import argparse
import json
import math
from pathlib import Path
import time

import mlx.core as mx
import mlx.optimizers as optim
import numpy as np
from mlx.utils import tree_flatten, tree_unflatten

from batches import batch, batches
from examples import RUN, entries
import fit
from joint import objective
import student

SEED = 413


def load(shard, distill):
    folder = Path(shard.get("dir", RUN))
    name = shard["sha256"]
    with np.load(folder / (name + ".npz")) as file:
        data = dict(file)
    if distill:
        soft = Path(shard.get("soft_dir", folder)) / (name + ".soft.npz")
        if not soft.exists():
            raise FileNotFoundError(f"{soft}: run proxy.py targets first")
        with np.load(soft) as file:
            data.update(file)
    else:
        data["states"] = np.load(folder / (name + ".npy"), mmap_mode="r")
    return data


def run(stage, shards, init, out, epochs, peak, betas, repeat, budget, freeze_mlp=True):
    distill = stage == "student"
    forward = student.forward if distill else fit.teacher
    if init == "fresh":
        w = student.initialize(mx.load(str(RUN / "teacher.npz"))) if distill else fit.initialize()
    else:
        w = dict(mx.load(str(init)))
    mx.eval(w)
    optimizer = optim.AdamW(learning_rate=peak, betas=betas, weight_decay=0.01)

    def loss(params, inputs):
        return objective(forward(params, inputs), inputs)

    differentiate = mx.value_and_grad(loss)
    plan = [(e, s) for e in range(epochs) for s in shards for _ in range(s.get("repeat", 1) if repeat else 1)]
    total = sum(s["heard_words"] for _, s in plan)
    seen = 0
    start = time.monotonic()
    for step, (epoch, shard) in enumerate(plan):
        data = load(shard, distill)
        order = list(batches(data["offsets"], budget))
        np.random.default_rng(SEED + step).shuffle(order)
        for a, b in order:
            inputs, words = batch(data, a, b, teacher=not distill)
            seen += words.stop - words.start
            progress = seen / total
            factor = min(progress / 0.03, 0.55 + 0.45 * math.cos(math.pi * progress))
            optimizer.learning_rate = peak * factor
            (_, terms), grad = differentiate(w, inputs)
            grad, length = optim.clip_grad_norm(grad, 1.)
            new = optimizer.apply_gradients(grad, w)
            if not distill and freeze_mlp:
                for name in ("scale", "up", "down", "final"):
                    new[name] = w[name] + (new[name] - w[name]) * 0.05
            w = new
            mx.eval(w, optimizer.state, terms, length)
            if not math.isfinite(length.item()):
                raise ArithmeticError((shard["sha256"], a, b))
    mx.savez(str(out), **w)
    return time.monotonic() - start


def targets(teacher_path, shards, suffix=".soft.npz"):
    """Teacher soft targets for added shards, matching fit.targets."""
    w = dict(mx.load(str(teacher_path)))
    for shard in shards:
        folder = Path(shard.get("dir", RUN))
        data = load(shard, False)
        soft_words = np.empty((len(data["words"]), 7), dtype=np.float16)
        for a, b in batches(data["offsets"], 6144):
            inputs, words = batch(data, a, b, teacher=True)
            boundary, casing = fit.teacher(w, inputs)
            mx.eval(boundary, casing)
            soft_words[words] = np.array(mx.concatenate([boundary, casing], axis=-1))
        path = Path(shard.get("soft_dir", folder)) / (shard["sha256"] + suffix)
        if path.is_symlink():
            raise PermissionError(f"{path} links to another workspace")
        np.savez(path, soft_words=soft_words)


def select(manifest, count, offset=0):
    shards = list(manifest)
    np.random.default_rng(SEED).shuffle(shards)
    return shards[offset:offset + count]


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stage", choices=["teacher", "student", "targets"])
    parser.add_argument("out", type=Path)
    parser.add_argument("--manifest", type=Path, help="shards.json style file; default is the pinned manifest")
    parser.add_argument("--extra", type=Path, nargs="*", default=[], help="JSON lists of additional shard entries")
    parser.add_argument("--count", type=int, default=10)
    parser.add_argument("--offset", type=int, default=0)
    parser.add_argument("--init", default="fresh")
    parser.add_argument("--epochs", type=int, default=1)
    parser.add_argument("--peak", type=float)
    parser.add_argument("--budget", type=int, default=6144)
    parser.add_argument("--score", action="store_true")
    args = parser.parse_args()
    mx.set_cache_limit(512 * 1024**2)
    mx.random.seed(SEED)
    if args.manifest:
        data = json.loads(args.manifest.read_text())
        manifest = entries(data) if isinstance(data, dict) else data
    else:
        from examples import manifest as pinned
        manifest = pinned()
    shards = select(manifest, args.count, args.offset) if args.count else []
    for path in args.extra:
        shards += json.loads(path.read_text())
    if args.stage == "targets":
        targets(args.init, shards)
        raise SystemExit
    distill = args.stage == "student"
    peak = args.peak or (0.00015 if distill else 0.001)
    betas = (0.9, 0.999 if distill else 0.98)
    seconds = run(args.stage, shards, args.init, args.out, args.epochs, peak, betas, True, args.budget)
    print("trained", args.out.name, len(shards), "shards", round(seconds, 1), "s", flush=True)
    if args.score:
        from fast_dev import DevSet, metrics, summary
        dev = DevSet(teacher=not distill)
        m = metrics(dev, dev.proposals(dev.logits(dict(mx.load(str(args.out))), args.stage)))
        args.out.with_suffix(".fast.json").write_text(json.dumps(m, indent=1))
        print(summary(args.out.stem, m), flush=True)
