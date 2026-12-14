"""Differentiable Phase 4 encoder with the exporter's exact tensor layout."""
import mlx.core as mx
import mlx.nn as nn

from joint import heads, logits
from reference import EMBED, VOCAB, WIDTH, INNER, LAYERS, HEADS, HEAD


def initialize(teacher):
    def linear(rows, cols):
        return mx.random.normal((rows, cols)) * (1/cols)**0.5

    w = heads(WIDTH)
    w["profile"] = teacher["profile"]
    w["embedding"] = mx.random.normal((VOCAB, EMBED)) * 0.35
    w["projection"] = linear(WIDTH, EMBED)
    for i in range(LAYERS):
        prefix = f"block{i}_"
        w[prefix+"first"] = mx.ones((WIDTH,))
        w[prefix+"qkv"] = linear(3*WIDTH, WIDTH)
        w[prefix+"out"] = linear(WIDTH, WIDTH) / (2*LAYERS)**0.5
        w[prefix+"second"] = mx.ones((WIDTH,))
        w[prefix+"pair"] = linear(2*INNER, WIDTH)
        w[prefix+"down"] = linear(WIDTH, INNER) / (2*LAYERS)**0.5
    w["norm"] = mx.ones((WIDTH,))
    return w


def forward(w, batch, dtype=mx.float32):
    def weight(key):
        return w[key].astype(dtype)

    x = weight("embedding")[batch["ids"]] @ weight("projection").T
    n, length = x.shape[:2]
    mask = batch["valid_tokens"][:, None, None, :]

    def rotate(t):
        return mx.fast.rope(t, HEAD, traditional=True, base=10000., scale=1., offset=0)

    for i in range(LAYERS):
        prefix = f"block{i}_"
        h = mx.fast.rms_norm(x, weight(prefix+"first"), 1e-5)
        qkv = (h @ weight(prefix+"qkv").T).reshape(n, length, 3, HEADS, HEAD)
        q, k, v = qkv.transpose(2, 0, 3, 1, 4)
        mixed = mx.fast.scaled_dot_product_attention(rotate(q), rotate(k), v, scale=HEAD**-0.5, mask=mask)
        x = x + mixed.transpose(0, 2, 1, 3).reshape(n, length, WIDTH) @ weight(prefix+"out").T
        h = mx.fast.rms_norm(x, weight(prefix+"second"), 1e-5)
        gate, up = mx.split(h @ weight(prefix+"pair").T, 2, axis=-1)
        x = x + (nn.silu(gate) * up) @ weight(prefix+"down").T
    x = mx.fast.rms_norm(x.astype(mx.float32), w["norm"], 1e-5)
    pooled = x.reshape(-1, WIDTH)[batch["gather"]].mean(1)
    return logits(w, pooled)
