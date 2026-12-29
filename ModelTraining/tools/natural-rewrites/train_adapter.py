#!/usr/bin/env python3
"""Trains an adapter further on a practice set, in one run over all of its rows.

Every step holds texts of like length. The adapter it saves is a running average of the weights,
which is steadier than those of the last step.
"""
import argparse
import json
import math
import os
import random
import time
from functools import partial

import mlx.core as mx
import mlx.nn as nn
import mlx.optimizers as optim
import yaml
from mlx.utils import tree_flatten, tree_map
from mlx_lm import load
from mlx_lm.tuner.utils import linear_to_lora_layers

from training_batches import batches, encoded, padded

ADAPTER_FILE = "adapters.safetensors"
MOST_WARMUP_STEPS = 200
MOST_VALID = 200
LOWEST_RATE = 0.05
CACHE_LIMIT = 6 << 30
STEPS_PER_REPORT = 20
CHECKS = 5


def learning_rate(step, steps, highest):
    warmup = min(MOST_WARMUP_STEPS, max(1, steps // 10))
    fall = LOWEST_RATE + (1 - LOWEST_RATE) * 0.5 * (1 + math.cos(math.pi * step / steps))
    return highest * min(1, (step + 1) / warmup) * fall


def answer_loss(model, tokens, scored):
    """The loss of the answers. Only their places get word scores, which saves most of the work."""
    hidden = model.model(tokens[:, :-1]).reshape(-1, model.args.hidden_size)
    weights = scored.reshape(-1)
    count = weights.size * 5 // 8
    places = mx.stop_gradient(mx.argpartition(-weights, count)[:count])
    if model.args.tie_word_embeddings:
        scores = model.model.embed_tokens.as_linear(hidden[places])
    else:
        scores = model.lm_head(hidden[places])
    losses = nn.losses.cross_entropy(
        scores.astype(mx.float32), tokens[:, 1:].reshape(-1)[places]
    )
    return (losses * weights[places]).sum() / weights.sum()


def read_rows(path, tokenizer, longest):
    with open(path, encoding="utf-8") as handle:
        rows = [encoded(line, tokenizer) for line in handle]
    return [row for row in rows if len(row[0]) <= longest]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", required=True)
    parser.add_argument("--iters", type=int, help="stop after this many steps, to try a run out")
    args = parser.parse_args()
    with open(args.config, encoding="utf-8") as handle:
        config = yaml.safe_load(handle)

    output, lora = config["adapter_path"], config["lora_parameters"]
    os.makedirs(output, exist_ok=True)
    rng = random.Random(config["seed"])
    mx.random.seed(config["seed"])
    mx.set_cache_limit(CACHE_LIMIT)
    model, tokenizer = load(config["model"])
    model.freeze()
    linear_to_lora_layers(model, len(model.layers), lora)
    model.load_weights(config["resume_adapter_file"], strict=False)
    with open(f"{output}/adapter_config.json", "w", encoding="utf-8") as handle:
        settings = {"fine_tune_type": "lora", "num_layers": -1, "lora_parameters": lora}
        json.dump(settings, handle)

    size = config["tokens_per_step"]

    def packed(rows, batch):
        return [mx.array(values) for values in padded(rows, batch, size)]

    train = read_rows(f"{config['data']}/train.jsonl", tokenizer, config["max_seq_length"])
    valid = read_rows(f"{config['data']}/valid.jsonl", tokenizer, config["max_seq_length"])
    valid = valid[:MOST_VALID]
    plan = batches(train, size, rng)[: args.iters]
    checks = [packed(valid, batch) for batch in batches(valid, size, rng)]

    def validation_loss():
        total = sum((answer_loss(model, *check) * check[1].sum()).item() for check in checks)
        return total / sum(scored.sum().item() for _, scored in checks)

    optimizer = optim.AdamW(
        learning_rate=config["learning_rate"], weight_decay=0, bias_correction=True
    )
    loss_and_gradients = nn.value_and_grad(model, answer_loss)
    state = [model.state, optimizer.state]

    @partial(mx.compile, inputs=state, outputs=state)
    def step(tokens, scored):
        loss, gradients = loss_and_gradients(model, tokens, scored)
        gradients, _ = optim.clip_grad_norm(gradients, config["max_grad_norm"])
        optimizer.update(model, gradients)
        return loss

    steps, average = len(plan), None
    print(f"{len(train)} rows, {steps} steps, validation {validation_loss():.4f}", flush=True)
    started, losses = time.time(), []
    for number, batch in enumerate(plan, 1):
        optimizer.learning_rate = learning_rate(number - 1, steps, config["learning_rate"])
        loss = step(*packed(train, batch))
        weights = model.trainable_parameters()
        # The first steps are far from the end, so the average forgets them faster.
        keep = min(config["average_decay"], number / (number + 9))
        if average is None:
            average = tree_map(mx.array, weights)
        else:
            average = tree_map(lambda old, new: old * keep + new * (1 - keep), average, weights)
        mx.eval(loss, state, average)
        losses.append(loss.item())
        if number % STEPS_PER_REPORT == 0:
            mean = sum(losses) / len(losses)
            print(f"{number}/{steps} loss {mean:.4f} {time.time() - started:.0f}s", flush=True)
            losses = []
        if number % max(1, steps // CHECKS) == 0 or number == steps:
            latest = tree_map(lambda values: values, weights)
            latest_loss = validation_loss()
            model.update(average)
            print(f"  validation {latest_loss:.4f}, average {validation_loss():.4f}", flush=True)
            model.update(latest)
            mx.save_safetensors(f"{output}/{ADAPTER_FILE}", dict(tree_flatten(average)))


if __name__ == "__main__":
    main()
