"""The student's training-time boundary and casing heads, scored with the runtime's encoder.

The shipped model keeps only the encoder; `dictation_heads.py` fits its output layers."""
import numpy as np
import torch
from torch.nn import functional as F

from reference import WIDTH, encoder, finite, states

PROFILE = 8


def checkpoint(path):
    with np.load(path, allow_pickle=False) as arrays:
        tensors = {k: torch.from_numpy(v) for k, v in arrays.items()}
    trunk = encoder(tensors)
    profile = finite(tensors, "profile", PROFILE)
    heads = [finite(tensors, name, rows, WIDTH+PROFILE) for name, rows in (("boundary", 3), ("casing", 4))]
    # Checkpoints trained with the retired sound-alike head still carry it.
    for retired in ("sound", "margin"):
        tensors.pop(retired, None)
    if tensors:
        raise ValueError(f"Unexpected tensors: {list(tensors)}")
    return *trunk, profile, heads


def predict(model, processor, text, parts, boundaries, observe):
    _, pooled = states(model, processor, text, parts, range(len(parts)))
    score(pooled, *model[4:], boundaries, observe)


def score(pooled, profile, heads, boundaries, observe):
    for i, row in enumerate(pooled):
        for fix, head in zip(("boundary", "casing"), heads, strict=True):
            if fix == "casing" or i in boundaries:
                observe(F.linear(torch.cat((row, profile)), head), fix, i)
