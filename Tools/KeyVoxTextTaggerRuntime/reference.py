"""CPU PyTorch oracle. All projections use the serialized W8A32 values."""
import math
import struct
import numpy as np
import torch
from torch.nn import functional as F
from piece_ranges import piece_ranges

VOCAB, EMBED, WIDTH, INNER, LAYERS, HEADS, CONTEXT, STRIDE = 32768, 104, 324, 840, 6, 6, 256, 64
HEAD = WIDTH // HEADS
PROFILE = 8


def checkpoint(path):
    with np.load(path, allow_pickle=False) as arrays:
        tensors = {k: torch.from_numpy(v) for k, v in arrays.items()}

    def take(key, *shape):
        value = tensors.pop(key)
        if value.shape != shape or value.dtype != torch.float32 or not value.isfinite().all():
            raise ValueError(key)
        return value

    embedding = take("embedding", VOCAB, EMBED)
    projection = take("projection", WIDTH, EMBED)
    blocks = []
    for i in range(LAYERS):
        prefix = f"block{i}_"
        blocks.append((take(prefix+"first", WIDTH), *take(prefix+"qkv", 3*WIDTH, WIDTH).chunk(3),
                       take(prefix+"out", WIDTH, WIDTH), take(prefix+"second", WIDTH),
                       *take(prefix+"pair", 2*INNER, WIDTH).chunk(2), take(prefix+"down", WIDTH, INNER)))
    norm = take("norm", WIDTH)
    profile = take("profile", PROFILE)
    heads = [take(name, rows, WIDTH+PROFILE) for name, rows in (("boundary", 3), ("casing", 4), ("sound", EMBED))]
    margin = take("margin", 1)
    if tensors:
        raise ValueError(f"Unexpected tensors: {list(tensors)}")
    return embedding, projection, blocks, norm, profile, heads, margin


def export(path, checks, trained=None):
    def half(tensor):
        data = tensor.half()
        if not data.isfinite().all():
            raise ValueError("FP16 overflow")
        stream.write(data.numpy().tobytes())
        return data.float()

    def linear(rows, cols, weights=None):
        if weights is None:
            weights = torch.empty(rows, cols).uniform_(-1/math.sqrt(cols), 1/math.sqrt(cols))
        scale = (weights.abs().amax(dim=1) / 127).half().float()
        scale[scale == 0] = 1
        quantized = (weights / scale[:, None]).round().clamp(-127, 127).to(torch.int8)
        stream.write(quantized.numpy().tobytes())
        matrix = quantized.float() * half(scale)[:, None]
        x = torch.randn(7, cols)
        checks.write(x.numpy().tobytes())
        checks.write(F.linear(x, matrix).numpy().tobytes())
        return matrix

    torch.manual_seed(413)
    with path.open("wb") as stream:
        stream.write(struct.pack("<4s9I", b"KVD1", VOCAB, EMBED, WIDTH, INNER, LAYERS,
                                 HEADS, CONTEXT, STRIDE, PROFILE))
        if trained is not None:
            embedding, projection, blocks, norm, profile, heads, margin = trained
            return (half(embedding), linear(*projection.shape, projection),
                    [tuple(half(w) if w.ndim == 1 else linear(*w.shape, w) for w in layer) for layer in blocks],
                    half(norm), half(profile), [linear(*w.shape, w) for w in heads], half(margin))
        embedding = half(torch.randn(VOCAB, EMBED))
        projection = linear(WIDTH, EMBED)
        blocks = []
        for _ in range(LAYERS):
            blocks.append((half(torch.ones(WIDTH)), *(linear(WIDTH, WIDTH) for _ in range(4)),
                           half(torch.ones(WIDTH)), linear(INNER, WIDTH), linear(INNER, WIDTH),
                           linear(WIDTH, INNER)))
        norm = half(torch.ones(WIDTH))
        profile = half(torch.randn(PROFILE))
        heads = [linear(n, WIDTH + PROFILE) for n in (3, 4, EMBED)]
        margin = half(torch.randn(1))
    return embedding, projection, blocks, norm, profile, heads, margin


def attention_fixture(path, length):
    # Include both transposed and non-transposed attention GEMMs.
    q, k, v = torch.randn(3, length, WIDTH)
    scores = q[:, :HEAD] @ k[:, :HEAD].T / math.sqrt(HEAD)
    mixed = scores.softmax(-1) @ v[:, :HEAD]
    with path.open("wb") as stream:
        for matrix in (q, k, v, scores, mixed):
            stream.write(matrix.numpy().tobytes())


def rms(x, scale):
    return x * torch.rsqrt(x.square().mean(-1, keepdim=True) + 1e-5) * scale


def encode(ids, embedding, projection, blocks, norm):
    x = F.linear(embedding[ids], projection)
    n = len(ids)
    theta = torch.arange(n)[:, None] * 10000 ** (-torch.arange(0, HEAD, 2).float()/HEAD)
    cos, sin = theta.cos(), theta.sin()

    def rotate(t):
        a, b = t[..., ::2], t[..., 1::2]
        return torch.stack((a*cos - b*sin, a*sin + b*cos), dim=-1).flatten(-2)

    for first, q, k, v, out, second, gate, up, down in blocks:
        h = rms(x, first)
        q, k, v = [F.linear(h, w).view(n, HEADS, HEAD).transpose(0, 1) for w in (q, k, v)]
        attention = (rotate(q) @ rotate(k).transpose(-1, -2) / math.sqrt(HEAD)).softmax(-1)
        x = x + F.linear((attention @ v).transpose(0, 1).reshape(n, WIDTH), out)
        h = rms(x, second)
        x = x + F.linear(F.silu(F.linear(h, gate)) * F.linear(h, up), down)
    return rms(x, norm)


def ordered(rows, decay=0.5):
    # An asymmetric recurrence makes both the order and the number of items observable.
    value = rows[0]
    for row in rows[1:]:
        value = value * decay + row
    return value


def predict(model, processor, text, parts, matches, boundaries, observe=None):
    embedding, projection, blocks, norm, profile, heads, margin = model
    tokens = processor.encode(text, out_type="immutable_proto").pieces
    ids = [p.id for p in tokens]
    last = max(0, len(ids) - CONTEXT)
    windows = sorted(set(range(0, last, STRIDE)) | {last})
    hidden = {s: encode(ids[s:s+CONTEXT], embedding, projection, blocks, norm) for s in windows}

    def best(first, end):
        return max(windows, key=lambda s: min(first-s, s+CONTEXT-end))

    def endpoint(i, shared):
        offset = best(i, i+1) if shared is None else shared
        return hidden[offset][i-offset]

    states = []
    for first, final in piece_ranges(processor, tokens, parts):
        shared = best(first, final+1)
        if first < shared or final >= shared + CONTEXT:
            shared = None
        states.append((endpoint(first, shared) + endpoint(final, shared)) * 0.5)

    return score(model, processor, ids, states, matches, boundaries, observe)


def score(model, processor, ids, states, matches, boundaries, observe):
    embedding, _, _, _, profile, heads, margin = model

    def candidate(phrase):
        words = [ordered(embedding[processor.encode(word)]) for word in phrase.split()]
        return ordered(words, decay=0.75)

    def project(row, index):
        return F.linear(torch.cat((row, profile)), heads[index])

    logits = []

    def record(row, fix, start, stop, actions):
        logits.append(row)
        if observe is not None:
            observe(row, fix, start, stop, actions)

    # Match the runtime trace order while using the full pooled reference.
    for first in range(0, len(states), STRIDE):
        stop = min(first+STRIDE, len(states))
        for i in range(first, stop):
            row = states[i]
            if i in boundaries:
                record(project(row, 0), "boundary", i, i+1, None)
            record(project(row, 1), "casing", i, i+1, None)
        for a, b, heard, choices in matches:
            if not first <= a < stop:
                continue
            query = project(ordered(states[a:b]), 2)
            scores = torch.stack([query @ candidate(seq) for seq in [heard, *choices]]) / math.sqrt(EMBED)
            scores[0] += margin.item()
            record(scores, "sound", a, b, choices)
    return dict(ids=ids, logits=torch.cat(logits).tolist(),
                probabilities=torch.cat([row.softmax(0) for row in logits]).tolist())
