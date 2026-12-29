#!/usr/bin/env python3
"""Averages the effect of two adapters on the model, then fits the result back into their rank."""
import argparse
import os
import shutil

import numpy as np
from safetensors.numpy import load_file, save_file

ADAPTER_FILE = "adapters.safetensors"
CONFIG_FILE = "adapter_config.json"


def blend_layer(a1, b1, a2, b2, share):
    """The closest adapter of the same rank to (1 - share) * a1 b1 + share * a2 b2.

    Also returns how much of the blend that adapter keeps, from 0 to 1.
    """
    rank = a1.shape[1]
    down = np.hstack([a1 * (1 - share), a2 * share])
    up = np.vstack([b1, b2])
    # Decomposing the small triangular factors gives the same result as the full weight matrix.
    down_basis, down_factor = np.linalg.qr(down)
    up_basis, up_factor = np.linalg.qr(up.T)
    left, strengths, right = np.linalg.svd(down_factor @ up_factor.T)
    kept = (strengths[:rank] ** 2).sum() / (strengths**2).sum()
    root = np.sqrt(strengths[:rank])
    lora_a = down_basis @ left[:, :rank] * root
    lora_b = (right[:rank].T * root).T @ up_basis.T
    return lora_a, lora_b, kept


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("first", help="adapter folder")
    parser.add_argument("second", help="adapter folder")
    parser.add_argument("share", type=float, help="share of the second adapter, from 0 to 1")
    parser.add_argument("output", help="adapter folder to write")
    args = parser.parse_args()

    first = load_file(os.path.join(args.first, ADAPTER_FILE))
    second = load_file(os.path.join(args.second, ADAPTER_FILE))
    if first.keys() != second.keys():
        raise SystemExit("The adapters do not change the same layers.")

    blended, kept = {}, []
    for name_a in first:
        if not name_a.endswith("lora_a"):
            continue
        name_b = name_a[:-1] + "b"
        layers = [
            adapter[name].astype(np.float64)
            for adapter in (first, second)
            for name in (name_a, name_b)
        ]
        lora_a, lora_b, layer_kept = blend_layer(*layers, args.share)
        blended[name_a] = np.ascontiguousarray(lora_a, dtype=np.float32)
        blended[name_b] = np.ascontiguousarray(lora_b, dtype=np.float32)
        kept.append(layer_kept)

    os.makedirs(args.output, exist_ok=True)
    save_file(blended, os.path.join(args.output, ADAPTER_FILE))
    shutil.copy(os.path.join(args.second, CONFIG_FILE), args.output)
    print(f"{len(blended)} tensors, kept of the blend: mean {np.mean(kept):.4f} worst {min(kept):.4f}")


if __name__ == "__main__":
    main()
