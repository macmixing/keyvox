"""CPU PyTorch oracle. All projections use the serialized W8A32 values."""
import math
import struct
import numpy as np
import torch
from torch.nn import functional as F
from piece_ranges import piece_ranges

VOCAB, EMBED, WIDTH, INNER, LAYERS, HEADS, CONTEXT, STRIDE = 32768, 104, 324, 840, 6, 6, 256, 64
HEAD = WIDTH // HEADS
BOUNDARY_HIDDEN, CASING_HIDDEN = 192, 96
# The base, up and down layers of the period and capital heads, in file order. The base layer reads one word
# and the up layer that word and the ones beside it; both read a constant after them in place of a bias.
HEAD_LAYERS = dict(boundary=(3, WIDTH + 1), boundary_up=(BOUNDARY_HIDDEN, 3 * WIDTH + 1),
                   boundary_down=(3, BOUNDARY_HIDDEN), casing=(2, WIDTH + 1),
                   casing_up=(CASING_HIDDEN, 2 * WIDTH + 1), casing_down=(2, CASING_HIDDEN))


def finite(tensors, key, *shape):
    value = tensors.pop(key)
    if value.shape != shape or value.dtype != torch.float32 or not value.isfinite().all():
        raise ValueError(key)
    return value


def encoder(tensors):
    """Takes the encoder's weights out of a student checkpoint."""
    def take(key, *shape):
        return finite(tensors, key, *shape)

    embedding = take("embedding", VOCAB, EMBED)
    projection = take("projection", WIDTH, EMBED)
    blocks = []
    for i in range(LAYERS):
        prefix = f"block{i}_"
        blocks.append((take(prefix+"first", WIDTH), *take(prefix+"qkv", 3*WIDTH, WIDTH).chunk(3),
                       take(prefix+"out", WIDTH, WIDTH), take(prefix+"second", WIDTH),
                       *take(prefix+"pair", 2*INNER, WIDTH).chunk(2), take(prefix+"down", WIDTH, INNER)))
    return embedding, projection, blocks, take("norm", WIDTH)


def checkpoint(path, head):
    """The student's encoder with the period and capital layers `dictation_heads.py` fitted on it.
    The student's own heads only served its training."""
    with np.load(path, allow_pickle=False) as arrays:
        trunk = encoder({k: torch.from_numpy(v) for k, v in arrays.items()})
    with np.load(head, allow_pickle=False) as arrays:
        layers = {k: torch.from_numpy(v) for k, v in arrays.items()}
    return *trunk, *(finite(layers, name, *shape) for name, shape in HEAD_LAYERS.items())


def w8_rows(weights):
    """The signed bytes of each row under W8A32 quantization and the row scales."""
    scale = (weights.abs().amax(dim=1) / 127).half().float()
    scale[scale == 0] = 1
    return (weights / scale[:, None]).round().clamp(-127, 127), scale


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
        quantized, scale = w8_rows(weights)
        stream.write(quantized.to(torch.int8).numpy().tobytes())
        matrix = quantized * half(scale)[:, None]
        x = torch.randn(7, cols)
        checks.write(x.numpy().tobytes())
        checks.write(F.linear(x, matrix).numpy().tobytes())
        return matrix

    torch.manual_seed(413)
    with path.open("wb") as stream:
        stream.write(struct.pack("<4s10I", b"KVD5", VOCAB, EMBED, WIDTH, INNER, LAYERS,
                                 HEADS, CONTEXT, STRIDE, BOUNDARY_HIDDEN, CASING_HIDDEN))
        if trained is not None:
            embedding, projection, blocks, norm, *heads = trained
            return (half(embedding), linear(*projection.shape, projection),
                    [tuple(half(w) if w.ndim == 1 else linear(*w.shape, w) for w in layer) for layer in blocks],
                    half(norm), *(linear(*head.shape, head) for head in heads))
        embedding = half(torch.randn(VOCAB, EMBED))
        projection = linear(WIDTH, EMBED)
        blocks = []
        for _ in range(LAYERS):
            blocks.append((half(torch.ones(WIDTH)), *(linear(WIDTH, WIDTH) for _ in range(4)),
                           half(torch.ones(WIDTH)), linear(INNER, WIDTH), linear(INNER, WIDTH),
                           linear(WIDTH, INNER)))
        norm = half(torch.ones(WIDTH))
        heads = [linear(*shape) for shape in HEAD_LAYERS.values()]
    return embedding, projection, blocks, norm, *heads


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


def pool_spans(model, processor, text, parts, token_spans):
    """Token IDs of the text and the pooled output of each inclusive (first, final) token span."""
    embedding, projection, blocks, norm = model[:4]
    tokens = processor.encode(text, out_type="immutable_proto").pieces
    ids = [p.id for p in tokens]
    last = max(0, len(ids) - CONTEXT)
    windows = sorted(set(range(0, last, STRIDE)) | {last})
    hidden = {}

    def best(first, end):
        return max(windows, key=lambda s: min(first - s, s + CONTEXT - end))

    def endpoint(i, shared):
        offset = best(i, i + 1) if shared is None else shared
        if offset not in hidden:
            hidden[offset] = encode(ids[offset:offset + CONTEXT], embedding, projection, blocks, norm)
        return hidden[offset][i - offset]

    pooled = []
    for first, final in token_spans:
        shared = best(first, final + 1)
        if first < shared or final >= shared + CONTEXT:
            shared = None
        pooled.append((endpoint(first, shared) + endpoint(final, shared)) * 0.5)
    return ids, pooled


def states(model, processor, text, parts, words):
    """Token IDs of the text and the pooled output of the given words."""
    tokens = processor.encode(text, out_type="immutable_proto").pieces
    ranges = list(piece_ranges(processor, tokens, parts))
    return pool_spans(model, processor, text, parts, [ranges[i] for i in words])


def boundary_triples(model, processor, text, parts, period_indices, capital_indices):
    """Token IDs, (h_after, h_prev, h_period) per sentence period, and (h_word, h_prev) per capital."""
    tokens = processor.encode(text, out_type="immutable_proto").pieces
    ranges = list(piece_ranges(processor, tokens, parts))
    spans_to_pool = []
    for i in period_indices:
        a0, a1 = ranges[i]
        p0, p1 = ranges[i - 1]
        d0, d1 = (p1 + 1, a0 - 1) if p1 + 1 <= a0 - 1 else (p1, p1)
        spans_to_pool.extend([(a0, a1), (p0, p1), (d0, d1)])
    for i in capital_indices:
        spans_to_pool.extend([ranges[i], ranges[i - 1]])
    ids, pooled = pool_spans(model, processor, text, parts, spans_to_pool)
    count = len(period_indices)
    triples = [tuple(pooled[3 * k:3 * k + 3]) for k in range(count)]
    rest = pooled[3 * count:]
    return ids, triples, [tuple(rest[2 * k:2 * k + 2]) for k in range(len(capital_indices))]


def head_logits(layers, word, beside=()):
    base, up, down = layers
    constant = torch.ones(1)
    hidden = F.silu(F.linear(torch.cat((word, *beside, constant)), up))
    return F.linear(torch.cat((word, constant)), base) + F.linear(hidden, down)


def predict(model, processor, text, parts, periods, capitals):
    """Scores in text order for the sentence periods before the words in `periods` and for the words in
    `capitals`."""
    boundary, casing = model[4:7], model[7:10]
    ids, triples, pairs = boundary_triples(model, processor, text, parts, periods, capitals)
    logits = {i: head_logits(boundary, after, (previous, period))
              for i, (after, previous, period) in zip(periods, triples, strict=True)}
    for i, (word, previous) in zip(capitals, pairs, strict=True):
        logits[i] = head_logits(casing, word, (previous,))
    rows = [logits[i] for i in sorted(logits)]
    return dict(ids=ids, logits=torch.cat(rows).tolist(),
                probabilities=torch.cat([row.softmax(0) for row in rows]).tolist())
