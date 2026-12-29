#!/usr/bin/env python3
"""Writes a model folder whose weights are exactly what the app's Q4_K_M file holds.

Training on it means the adapter learns against the model it runs with in the app.
"""
import argparse
import collections
import json
import os
import shutil

import gguf
import numpy as np
from safetensors.numpy import save_file

MODEL_TENSORS = {
    "token_embd.weight": "model.embed_tokens.weight",
    "output_norm.weight": "model.norm.weight",
    "output.weight": "lm_head.weight",
}
LAYER_TENSORS = {
    "attn_q": "self_attn.q_proj",
    "attn_k": "self_attn.k_proj",
    "attn_v": "self_attn.v_proj",
    "attn_output": "self_attn.o_proj",
    "ffn_gate": "mlp.gate_proj",
    "ffn_up": "mlp.up_proj",
    "ffn_down": "mlp.down_proj",
    "attn_norm": "input_layernorm",
    "ffn_norm": "post_attention_layernorm",
}


def model_name(gguf_name):
    if gguf_name in MODEL_TENSORS:
        return MODEL_TENSORS[gguf_name]
    _, layer, tensor, suffix = gguf_name.split(".")
    return f"model.layers.{layer}.{LAYER_TENSORS[tensor]}.{suffix}"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("gguf", help="the Q4_K_M file the app downloads")
    parser.add_argument("base_model", help="folder of the original model, for its other files")
    parser.add_argument("output", help="folder to write")
    args = parser.parse_args()

    shutil.copytree(args.base_model, args.output, dirs_exist_ok=True)
    weights, types = {}, collections.Counter()
    for tensor in gguf.GGUFReader(args.gguf).tensors:
        types[tensor.tensor_type.name] += 1
        values = gguf.quants.dequantize(tensor.data, tensor.tensor_type).astype(np.float32)
        shape = [int(size) for size in reversed(tensor.shape)]
        weights[model_name(tensor.name)] = values.reshape(shape)
    save_file(
        weights, os.path.join(args.output, "model.safetensors"), metadata={"format": "pt"}
    )

    config_path = os.path.join(args.output, "config.json")
    with open(config_path, encoding="utf-8") as handle:
        config = json.load(handle)
    config["torch_dtype"] = "float32"
    config["tie_word_embeddings"] = "lm_head.weight" not in weights
    with open(config_path, "w", encoding="utf-8") as handle:
        json.dump(config, handle, indent=1)
    print(dict(types), len(weights), "tied", config["tie_word_embeddings"])


if __name__ == "__main__":
    main()
