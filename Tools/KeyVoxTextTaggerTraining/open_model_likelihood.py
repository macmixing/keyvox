"""Score the questions from `label_checks.py` with an open language model.

For each one the model reads the words on the left and gives the log-likelihood of every way to write on:
with the period and a capital, joined by a space, and joined by a comma. Rerun with the same output to
continue."""
import argparse
from collections import defaultdict
import json
import os
from pathlib import Path

import mlx.core as mx
from mlx_lm import load
from mlx_lm.models.cache import KVCache, make_prompt_cache
import numpy as np

MODEL, REVISION = "mlx-community/Qwen3-4B-4bit", "4dcb3d101c2a062e5c1d4bb173588c54ea6c4d25"
# Words and tokens read on the left, words on the right, and questions per batch.
LEFT_WORDS, LEFT_TOKENS, RIGHT_WORDS, BATCH = 60, 40, 12, 32


def variants(right, keep_capital):
    lowered = right if keep_capital else right[0].lower() + right[1:]
    return [". " + right[0].upper() + right[1:], " " + lowered, ", " + lowered]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("questions", type=Path)
    parser.add_argument("out", type=Path)
    args = parser.parse_args()
    model, tokenizer = load(MODEL, revision=REVISION)

    def encode(text):
        return tokenizer.encode(text, add_special_tokens=False)

    questions = json.loads(args.questions.read_text())
    scores = json.loads(args.out.read_text()) if args.out.exists() else {}
    groups = defaultdict(list)
    for name, (left, right, keep_capital) in questions.items():
        if name in scores:
            continue
        context = encode(" ".join(left.split()[-LEFT_WORDS:]))[-LEFT_TOKENS:]
        right = " ".join(right.split()[:RIGHT_WORDS])
        if not context or not right:
            scores[name] = None
            continue
        ways = [encode(way) for way in variants(right, keep_capital)]
        groups[len(context)].append((max(map(len, ways)), name, context, ways))

    def save():
        part = args.out.with_suffix(".part")
        part.write_text(json.dumps(scores))
        os.replace(part, args.out)

    done = 0
    for length in sorted(groups):
        rows = sorted(groups[length], key=lambda row: row[0])
        for start in range(0, len(rows), BATCH):
            batch = rows[start:start + BATCH]
            count = len(batch[0][3])
            cache = make_prompt_cache(model)
            first = model(mx.array([row[2] for row in batch]), cache=cache)[:, -1].astype(mx.float32)
            # Every way to write on reuses what the model made of the left side.
            repeated = []
            for layer in cache:
                keys, values = layer.keys_and_values()
                copy = KVCache()
                copy.state = (mx.repeat(keys, count, 0), mx.repeat(values, count, 0), layer.offset)
                repeated.append(copy)
            ways = [way for row in batch for way in row[3]]
            width = max(map(len, ways))
            tokens, mask = np.zeros((len(ways), width), np.int32), np.zeros((len(ways), width), np.float32)
            for j, way in enumerate(ways):
                tokens[j, :len(way)] = way
                mask[j, :len(way)] = 1
            logits = model(mx.array(tokens), cache=repeated).astype(mx.float32)
            logits = mx.concatenate([mx.repeat(first, count, 0)[:, None], logits[:, :-1]], 1)
            chosen = mx.take_along_axis(logits, mx.array(tokens)[..., None], -1)[..., 0] - mx.logsumexp(logits, -1)
            totals = np.array((chosen * mx.array(mask)).sum(1)).reshape(-1, count)
            for row, total in zip(batch, totals, strict=True):
                scores[row[1]] = total.tolist()
            done += len(batch)
            if done // 2048 != (done - len(batch)) // 2048:
                print(done, sum(map(len, groups.values())), flush=True)
                save()
    save()


if __name__ == "__main__":
    main()
