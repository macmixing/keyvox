"""Works on the effect of an adapter: for every layer, the change its two factors make together."""
import json
import os

import numpy as np
from safetensors.numpy import load_file, save_file

ADAPTER_FILE = "adapters.safetensors"
CONFIG_FILE = "adapter_config.json"


def layers(adapter):
    """The names of both factors of every layer."""
    for name in adapter:
        if name.endswith("lora_a"):
            yield name, name[:-1] + "b"


def read_adapter(folder):
    """The factors of an adapter, and the scale they were trained at."""
    with open(os.path.join(folder, CONFIG_FILE), encoding="utf-8") as handle:
        scale = json.load(handle)["lora_parameters"]["scale"]
    return load_file(os.path.join(folder, ADAPTER_FILE)), scale


def write_adapter(folder, factors, rank, scale):
    os.makedirs(folder, exist_ok=True)
    save_file(
        {name: np.ascontiguousarray(values, dtype=np.float32) for name, values in factors.items()},
        os.path.join(folder, ADAPTER_FILE),
    )
    lora = {"rank": rank, "scale": scale, "dropout": 0.0}
    config = {"fine_tune_type": "lora", "num_layers": -1, "lora_parameters": lora}
    with open(os.path.join(folder, CONFIG_FILE), "w", encoding="utf-8") as handle:
        json.dump(config, handle)
