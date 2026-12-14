"""Build shared word and candidate coordinates, preserving full long-window context."""
import functools

import mlx.core as mx
import numpy as np
import sentencepiece

from examples import LOCAL, RUN, TABLE, read_table
from reference import CONTEXT, STRIDE
from table import LIMIT


class Alternatives:
    def __init__(self):
        rows = read_table(TABLE)
        self.sound_weights = np.load(RUN/"sound-weights.npy")
        vocab = {}
        self.lookup = np.zeros((len(rows), LIMIT+1), dtype=np.int32)
        for i, (heard, choices) in enumerate(rows.items()):
            for j, name in enumerate([heard, *choices]):
                self.lookup[i, j] = vocab.setdefault(name, len(vocab)+1)

        processor = sentencepiece.SentencePieceProcessor(model_file=str(LOCAL / "english.model"))
        encode = functools.lru_cache(None)(processor.encode)
        # Expand the two ordered recurrences into weighted embedding gathers.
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

    def batch(self, indices):
        phrases, inverse = np.unique(self.lookup[indices], return_inverse=True)
        starts = self.offsets[phrases]
        sizes = self.offsets[phrases+1] - starts
        owners = np.repeat(np.arange(len(starts), dtype=np.int32), sizes)
        positions = np.arange(len(owners)) + (starts + sizes - sizes.cumsum())[owners]
        return dict(tokens=self.tokens[positions], scales=self.scales[positions], owners=owners,
                    choices=inverse.astype(np.int32), valid=phrases != 0)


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


def batch(data, start, end, alternatives, *, teacher=False):
    offsets = data["offsets"][start:end+1]
    word_slice = slice(offsets[0, 2], offsets[-1, 2])
    span_slice = slice(offsets[0, 3], offsets[-1, 3])
    words = data["words"][word_slice]
    sound = data["sound"][span_slice]
    bases = np.repeat(offsets[:-1, 2] - offsets[0, 2], np.diff(offsets[:, 3]))
    lengths = sound[:, 1] - sound[:, 0]
    owners = np.repeat(np.arange(len(sound), dtype=np.int32), lengths)
    decay = lengths.cumsum()[owners]-1-np.arange(len(owners))
    indices = (bases+sound[:, 1]-1)[owners] - decay
    result = alternatives.batch(sound[:, 2])
    result.update(span=owners, indices=indices.astype(np.int32), decay=(0.5**decay).astype(np.float32),
                  labels=words[:, 4:], target=sound[:, 3],
                  sound_weight=alternatives.sound_weights[sound[:, 2], sound[:, 3]])
    if teacher:
        result["states"] = data["states"][word_slice]
    else:
        result.update(windows(data["student"], offsets, words[:, 2:4]))
        result["soft_words"] = data["soft_words"][word_slice]
        result["soft_spans"] = data["soft_spans"][span_slice]
    return {k: mx.array(v) for k, v in result.items()}, word_slice, span_slice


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
