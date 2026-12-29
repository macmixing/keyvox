#!/usr/bin/env python3
"""Adds up the effect of one or more adapters by their shares, in the rank that is asked for."""
import argparse

import numpy as np

from adapter_effect import layers, read_adapter, write_adapter


def weighted_folder(text):
    share, _, folder = text.partition("=")
    return float(share), folder


def squeezed(lora_a, lora_b, rank):
    """The closest product of this rank. Also how much there was, and how much it keeps."""
    a_basis, a_factor = np.linalg.qr(lora_a)
    b_basis, b_factor = np.linalg.qr(lora_b.T)
    left, strengths, right = np.linalg.svd(a_factor @ b_factor.T)
    root = np.sqrt(strengths[:rank])
    small_a = (a_basis @ left[:, :rank]) * root
    small_b = root[:, None] * (right[:rank] @ b_basis.T)
    return small_a, small_b, (strengths**2).sum(), (strengths[:rank] ** 2).sum()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", help="adapter folder to write")
    parser.add_argument("rank", type=int)
    parser.add_argument("scale", type=float, help="the scale of the adapter to write")
    parser.add_argument(
        "adapters", nargs="+", type=weighted_folder, metavar="share=folder", help="such as 0.5=run"
    )
    args = parser.parse_args()

    # A share counts at the strength an adapter was trained with.
    adapters = [
        (share * scale / args.scale, adapter)
        for share, (adapter, scale) in (
            (share, read_adapter(folder)) for share, folder in args.adapters
        )
    ]
    small, whole, kept = {}, 0, 0
    for name_a, name_b in layers(adapters[0][1]):
        joined_a = np.concatenate([adapter[name_a].astype(np.float64) for _, adapter in adapters], 1)
        joined_b = np.concatenate(
            [adapter[name_b].astype(np.float64) * weight for weight, adapter in adapters], 0
        )
        small[name_a], small[name_b], layer_whole, layer_kept = squeezed(
            joined_a, joined_b, args.rank
        )
        whole += layer_whole
        kept += layer_kept
    write_adapter(args.output, small, args.rank, args.scale)
    print(f"{len(small)} tensors, kept {kept / whole:.4f} of the effect")


if __name__ == "__main__":
    main()
