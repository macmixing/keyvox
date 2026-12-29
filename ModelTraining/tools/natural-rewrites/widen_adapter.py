#!/usr/bin/env python3
"""Gives an adapter a higher rank without changing its effect, so it has room to learn more."""
import argparse

import numpy as np

from adapter_effect import layers, read_adapter, write_adapter

SEED = 3


def widened(lora_a, lora_b, rank, rng):
    """The same product with more columns. The new ones start out without any effect."""
    basis, factor = np.linalg.qr(lora_a)
    left, strengths, right = np.linalg.svd(factor @ lora_b, full_matrices=False)
    root, used = np.sqrt(strengths), len(strengths)
    wide_a = np.zeros((lora_a.shape[0], rank))
    wide_b = np.zeros((rank, lora_b.shape[1]))
    wide_a[:, :used] = (basis @ left) * root
    wide_b[:used] = root[:, None] * right
    inputs = lora_a.shape[0]
    wide_a[:, used:] = rng.uniform(-1, 1, (inputs, rank - used)) / np.sqrt(inputs)
    return wide_a, wide_b


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", help="adapter folder")
    parser.add_argument("output", help="adapter folder to write")
    parser.add_argument(
        "strength",
        type=float,
        help="the scale to keep the effect of, which may differ from the trained one",
    )
    parser.add_argument("rank", type=int)
    parser.add_argument("scale", type=float, help="the scale to train the wide adapter at")
    args = parser.parse_args()

    adapter, _ = read_adapter(args.source)
    rng = np.random.default_rng(SEED)
    wide = {}
    for name_a, name_b in layers(adapter):
        lora_a = adapter[name_a].astype(np.float64)
        lora_b = adapter[name_b].astype(np.float64) * args.strength / args.scale
        wide[name_a], wide[name_b] = widened(lora_a, lora_b, args.rank, rng)
    write_adapter(args.output, wide, args.rank, args.scale)
    print(len(wide), "tensors")


if __name__ == "__main__":
    main()
