"""Build shared word coordinates, preserving full long-window context."""
from pathlib import Path
import sys

import mlx.core as mx
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "KeyVoxTextTaggerRuntime"))
from reference import CONTEXT, STRIDE


def windows(tokens, offsets, endpoints):
    sizes = np.diff(offsets, axis=0)
    length = min(CONTEXT, sizes[:, 1].max())
    starts = offsets[:-1, 1].copy()
    lengths = np.minimum(length, sizes[:, 1])
    ids = np.repeat(np.arange(len(sizes)), sizes[:, 2])
    gather = endpoints + ids[:, None] * length
    if sizes[:, 1].max() > CONTEXT:
        extra = []
        for i in np.flatnonzero(sizes[:, 1] > CONTEXT):
            last = sizes[i, 1] - CONTEXT
            shifts = np.array([*range(0, last, STRIDE), last])
            blocks = np.array([i, *range(len(starts)+len(extra), len(starts)+len(extra)+len(shifts)-1)])
            extra.extend(starts[i] + shifts[1:])
            for j in np.flatnonzero(ids == i):
                a, b = endpoints[j]
                left, right = a-shifts, shifts+CONTEXT-1-b
                best = np.minimum(left, right).argmax()
                for k, pos in enumerate((a, b)):
                    index = best if min(left[best], right[best]) >= 0 else np.minimum(
                        pos-shifts, shifts+CONTEXT-1-pos).argmax()
                    gather[j, k] = blocks[index]*length + pos-shifts[index]
        starts = np.concatenate([starts, extra])
        lengths = np.append(lengths, np.full(len(extra), length))
    positions = np.arange(length)
    padded = tokens[np.minimum(starts[:, None] + positions, len(tokens)-1)]
    return dict(ids=padded, valid_tokens=positions < lengths[:, None], gather=gather.astype(np.int32))


def batch(data, start, end, *, teacher=False):
    offsets = data["offsets"][start:end+1]
    word_slice = slice(offsets[0, 2], offsets[-1, 2])
    words = data["words"][word_slice]
    result = dict(labels=words[:, 4:])
    if teacher:
        result["states"] = data["states"][word_slice]
    else:
        result.update(windows(data["student"], offsets, words[:, 2:4]))
        result["soft_words"] = data["soft_words"][word_slice]
    return {k: mx.array(v) for k, v in result.items()}, word_slice


def batches(offsets, budget):
    sizes = np.diff(offsets[:, 2])
    start = 0
    while start < len(sizes):
        end = np.searchsorted(offsets[:, 2], offsets[start, 2]+budget, side="right")-1
        end = max(start+1, end)
        if offsets[-1, 2]-offsets[end, 2] < budget//4:
            end = len(sizes)
        yield start, end
        start = end
