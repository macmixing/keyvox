"""Cache frozen mmBERT activations immediately before the final pointwise MLP."""
import json
import time

import mlx.core as mx
import mlx.nn as nn
import numpy as np

from examples import RUN, PINS, digest, manifest

CONFIG = json.loads((RUN / "config.json").read_text())
LAST = CONFIG["num_hidden_layers"] - 1
WIDTH = CONFIG["hidden_size"]


def weights():
    import torch
    path = RUN / "pytorch_model.bin"
    if digest(path) != PINS[path.name]:
        raise ValueError(path)
    state = torch.load(path, weights_only=True, map_location="cpu")
    return {k[6:-7]: mx.array(v.float().numpy()) for k, v in state.items() if k.startswith("model.")}


def norm(x, scale):
    return mx.fast.layer_norm(x, scale, None, CONFIG["norm_eps"])


def mlp(x, scale, up, down):
    value, gate = mx.split(norm(x, scale) @ up.T, 2, axis=-1)
    return x + (nn.gelu(value) * gate) @ down.T


def last_weights(w):
    return [w[f"layers.{LAST}.{key}"] for key in ("mlp_norm", "mlp.Wi", "mlp.Wo")] + [w["final_norm"]]


def frozen(w, ids, lengths):
    heads = CONFIG["num_attention_heads"]
    size = WIDTH // heads
    batch, length = ids.shape
    positions = mx.arange(length)
    mask = positions < lengths[:, None, None, None]
    local = mask & (mx.abs(positions - positions[:, None]) <= CONFIG["local_attention"] // 2)
    x = norm(w["embeddings.tok_embeddings"][ids], w["embeddings.norm"])
    for i in range(LAST+1):
        prefix = f"layers.{i}."
        h = norm(x, w[prefix+"attn_norm"]) if i else x
        qkv = (h @ w[prefix+"attn.Wqkv"].T).reshape(batch, length, 3, heads, size)
        q, k, v = qkv.transpose(2, 0, 3, 1, 4)
        global_layer = i % CONFIG["global_attn_every_n_layers"] == 0
        base = CONFIG["global_rope_theta" if global_layer else "local_rope_theta"]

        def rotate(t):
            return mx.fast.rope(t, size, traditional=False, base=base, scale=1., offset=0)

        context = mx.fast.scaled_dot_product_attention(
            rotate(q), rotate(k), v, scale=size**-0.5, mask=mask if global_layer else local)
        x = x + context.transpose(0, 2, 1, 3).reshape(batch, length, WIDTH) @ w[prefix+"attn.Wo"].T
        if i < LAST:
            x = mlp(x, w[prefix+"mlp_norm"], w[prefix+"mlp.Wi"], w[prefix+"mlp.Wo"])
    return x


def verify(w, ids, lengths):
    import torch
    from transformers import ModernBertConfig, ModernBertModel
    torch.set_num_threads(4)
    config = ModernBertConfig(**CONFIG, reference_compile=False, attn_implementation="eager")
    model = ModernBertModel(config).eval()
    model.load_state_dict({k+".weight": torch.from_numpy(np.array(v)) for k, v in w.items()})
    valid = np.arange(ids.shape[1]) < lengths[:, None]
    with torch.no_grad():
        ref = model(torch.tensor(ids), attention_mask=torch.tensor(valid).long()).last_hidden_state.numpy()
    for dtype in (mx.float32, mx.float16):
        tensors = {k: v.astype(dtype) for k, v in w.items()}
        hidden = frozen(tensors, mx.array(ids), mx.array(lengths))
        scale, up, down, final = last_weights(tensors)
        result = np.array(norm(mlp(hidden, scale, up, down), final).astype(mx.float32))
        diff = (ref-result)[valid]
        relative = np.linalg.norm(diff) / np.linalg.norm(ref[valid])
        print(dtype, "max", abs(diff).max(), "relative L2", relative)
        assert relative < (0.0001 if dtype == mx.float32 else 0.03)


def cache(w, shard):
    name = shard["sha256"]
    dest = RUN / (name + ".npy")
    if dest.exists():
        return
    with np.load(RUN / (name + ".npz")) as data:
        offsets, tokens, words = data["offsets"], data["teacher"], data["words"]
    sizes = np.diff(offsets, axis=0)
    result = np.empty((len(words), 2, WIDTH), dtype=np.float16)
    end = len(sizes)
    while end:
        length = sizes[end-1, 0]
        start = max(0, end - max(1, 16384 // length))
        count = end-start
        positions = offsets[start:end, 0, None] + np.arange(length)
        ids = tokens[positions]
        indices = slice(offsets[start, 2], offsets[end, 2])
        rows = np.repeat(np.arange(count), sizes[start:end, 2])
        endpoints = words[indices, :2] + rows[:, None] * length
        x = frozen(w, mx.array(ids), mx.array(sizes[start:end, 0]))
        result[indices] = np.asarray(x.reshape(-1, WIDTH)[mx.array(endpoints)])
        end = start
    if not np.isfinite(result).all():
        raise ArithmeticError(name)
    with dest.with_suffix(".pending").open("wb") as out:
        np.save(out, result)
    dest.with_suffix(".pending").replace(dest)


if __name__ == "__main__":
    mx.set_cache_limit(512*1024**2)
    tensors = weights()
    shards = manifest()
    with np.load(RUN / (shards[0]["sha256"] + ".npz")) as first:
        offsets = first["offsets"]
        rows = np.array([0, len(offsets)//2, len(offsets)-2])
        lengths = np.diff(offsets[:, 0])[rows]
        verify(tensors, first["teacher"][offsets[rows, 0, None] + np.arange(lengths.max())], lengths)
    tensors = {k: v.astype(mx.float16) for k, v in tensors.items()}
    mx.eval(tensors)
    for i, shard in enumerate(shards):
        start = time.monotonic()
        cache(tensors, shard)
        print(i, shard["rows"], round(time.monotonic()-start, 2), flush=True)
