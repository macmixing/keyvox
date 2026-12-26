#!/usr/bin/env python3
"""Copies a model folder with its weights in bfloat16, the precision training runs in."""
import argparse
import json
import os
import shutil

import mlx.core as mx


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", help="folder written by dequant.py")
    parser.add_argument("output", help="folder to write")
    args = parser.parse_args()

    os.makedirs(args.output, exist_ok=True)
    for entry in os.scandir(args.source):
        if entry.is_file() and not entry.name.endswith(".safetensors"):
            shutil.copy(entry.path, args.output)
    weights = mx.load(os.path.join(args.source, "model.safetensors"))
    mx.save_safetensors(
        os.path.join(args.output, "model.safetensors"),
        {name: values.astype(mx.bfloat16) for name, values in weights.items()},
        metadata={"format": "mlx"},
    )

    config_path = os.path.join(args.output, "config.json")
    with open(config_path, encoding="utf-8") as handle:
        config = json.load(handle)
    config["torch_dtype"] = "bfloat16"
    with open(config_path, "w", encoding="utf-8") as handle:
        json.dump(config, handle, indent=1)


if __name__ == "__main__":
    main()
