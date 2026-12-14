"""Train the final teacher block, cache its targets, then distill the shipping student."""
import argparse
import math
import time

import mlx.core as mx
import mlx.optimizers as optim
import numpy as np
from mlx.utils import tree_flatten, tree_unflatten

from batches import Alternatives, batch, batches
from examples import RUN, manifest
from joint import heads, logits, objective
import mmbert
import student

SEED = 413
BUDGET = 6144


def initialize():
    w = heads(mmbert.WIDTH)
    w["scale"], w["up"], w["down"], w["final"] = mmbert.last_weights(mmbert.weights())
    return w


def teacher(w, batch):
    hidden = mmbert.mlp(batch["states"].astype(mx.float16),
                        *(w[k].astype(mx.float16) for k in ("scale", "up", "down")))
    x = mmbert.norm(hidden.astype(mx.float32), w["final"]).mean(1)
    return logits(w, x, batch)


def load(shard, distill):
    name = shard["sha256"]
    with np.load(RUN / (name+".npz")) as file:
        data = dict(file)
    if distill:
        with np.load(RUN / (name+".soft.npz")) as file:
            data.update(file)
    else:
        data["states"] = np.load(RUN / (name+".npy"), mmap_mode="r")
    return data


def targets(w, alternatives, shards):
    for i, shard in enumerate(shards):
        start = time.monotonic()
        data = load(shard, False)
        soft_words = np.empty((len(data["words"]), 7), dtype=np.float16)
        soft_spans = np.empty((len(data["sound"]), alternatives.lookup.shape[1]), dtype=np.float16)
        for a, b in batches(data["offsets"], BUDGET):
            inputs, words, spans = batch(data, a, b, alternatives, teacher=True)
            boundary, casing, sound = teacher(w, inputs)
            mx.eval(boundary, casing, sound)
            soft_words[words] = np.array(mx.concatenate([boundary, casing], axis=-1))
            soft_spans[spans] = np.array(sound)
        if not np.isfinite(soft_words).all() or not np.isfinite(soft_spans).all():
            raise ArithmeticError("Invalid teacher logits")
        np.savez(RUN / (shard["sha256"]+".soft.npz"), soft_words=soft_words, soft_spans=soft_spans)
        print("targets", i, round(time.monotonic()-start, 2))


def fit(stage, alternatives, shards, resume, epoch=1):
    distill = stage == "student"
    forward = student.forward if distill else teacher
    peak = (0.00015 if distill else 0.001) / epoch
    optimizer = optim.AdamW(learning_rate=peak, betas=(0.9, 0.999 if distill else 0.98), weight_decay=0.01)
    suffix = "" if epoch == 1 else f"-{epoch}"
    checkpoint = RUN / (stage + suffix + ".checkpoint.npz")
    if resume:
        state = tree_unflatten(list(mx.load(str(checkpoint)).items()))
        w, optimizer.state = state["model"], state["optimizer"]
        if state["epoch"].item() != epoch:
            raise ValueError("Wrong pass for resume")
        first = state["next"].item()
    elif epoch > 1:
        state = tree_unflatten(list(mx.load(str(RUN / (stage+".checkpoint.npz"))).items()))
        if state["epoch"].item() != epoch-1 or state["next"].item() != len(shards):
            raise ValueError("Previous pass is incomplete or out of sequence")
        w, optimizer.state = state["model"], state["optimizer"]
        first = 0
    else:
        first = 0
        w = student.initialize(mx.load(str(RUN/"teacher.npz"))) if distill else initialize()
    mx.eval(w)

    def loss(params, inputs):
        return objective(forward(params, inputs), inputs)

    differentiate = mx.value_and_grad(loss)
    total = sum(s["heard_words"] for s in shards)
    seen = sum(s["heard_words"] for s in shards[:first])
    for i, shard in enumerate(shards[first:], first):
        start = time.monotonic()
        data = load(shard, distill)
        order = list(batches(data["offsets"], BUDGET))
        np.random.default_rng(SEED+i+(epoch-1)*len(shards)).shuffle(order)
        report = []
        for a, b in order:
            inputs, words, _ = batch(data, a, b, alternatives, teacher=not distill)
            seen += words.stop-words.start
            progress = seen/total
            factor = min(progress/0.03, 0.55+0.45*math.cos(math.pi*progress))
            optimizer.learning_rate = peak*factor
            (_, terms), grad = differentiate(w, inputs)
            grad, length = optim.clip_grad_norm(grad, 1.)
            new = optimizer.apply_gradients(grad, w)
            if not distill:
                for name in ("scale", "up", "down", "final"):
                    new[name] = w[name] + (new[name]-w[name])*0.05
            w = new
            mx.eval(w, optimizer.state, terms, length)
            if not math.isfinite(length.item()):
                raise ArithmeticError((i, a, b))
            report.append(np.array(terms))
        print(stage, i, seen, np.mean(report, axis=0), round(time.monotonic()-start, 2))
        state = dict(model=w, optimizer=optimizer.state, epoch=mx.array(epoch), next=mx.array(i+1))
        pending = RUN / (stage+".pending.npz")
        mx.savez(str(pending), **dict(tree_flatten(state)))
        pending.replace(checkpoint)
    assert seen == total
    mx.savez(str(RUN / (stage+suffix+".npz")), **w)


if __name__ == "__main__":
    mx.set_cache_limit(512*1024**2)
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stage", choices=["teacher", "targets", "student"])
    parser.add_argument("--resume", action="store_true")
    parser.add_argument("--epoch", type=int, default=1)
    args = parser.parse_args()
    mx.random.seed(SEED)
    choices = Alternatives()
    # Learn basic copy and replacement decisions before correcting the
    # positive distribution. Distill with the corrected mix throughout.
    if args.stage == "teacher" and args.epoch <= 3:
        choices.sound_weights.fill(1.)
    shards = manifest()
    np.random.default_rng(SEED+args.epoch-1).shuffle(shards)
    if args.stage == "targets":
        targets(mx.load(str(RUN/"teacher.npz")), choices, shards)
    else:
        fit(args.stage, choices, shards, args.resume, args.epoch)
