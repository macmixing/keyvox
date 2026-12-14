"""FP32 teacher on dev. Reuse only the immutable prefix up to the last MLP."""
import json

import numpy as np
import torch
from torch.nn import functional as F
from tokenizers import Tokenizer
from transformers import ModernBertConfig, ModernBertModel

from examples import RUN, PINS, digest, teacher_endpoints
from reference import score


class TeacherReference:
    def __init__(self, path):
        with np.load(path) as data:
            self.params = {name: torch.from_numpy(data[name]) for name in data.files}
        self.config = ModernBertConfig(**json.loads((RUN/"config.json").read_text()),
                                       reference_compile=False, attn_implementation="eager")
        self.model = None
        self.tokenizer = Tokenizer.from_file(str(RUN/"tokenizer.json"))

    def encoder(self):
        if self.model is None:
            path = RUN/"pytorch_model.bin"
            if digest(path) != PINS[path.name]:
                raise ValueError("Teacher checksum mismatch")
            self.model = ModernBertModel(self.config).eval()
            weights = torch.load(path, weights_only=True, map_location="cpu")
            self.model.load_state_dict({k[6:]: v for k, v in weights.items() if k.startswith("model.")})
            self.model.layers[-1].mlp_norm.register_forward_pre_hook(self.capture)
        return self.model

    def capture(self, layer, args):
        self.hidden = args[0]

    def __call__(self, processor, text, parts, matches, boundaries, observe):
        import hashlib
        tokenized = self.tokenizer.encode(text)
        endpoints = teacher_endpoints(parts, *zip(*tokenized.offsets[1:-1]))
        indices = torch.tensor(endpoints)+1
        cache = RUN/"dev-states"
        cache.mkdir(exist_ok=True)
        fingerprint = hashlib.sha256(json.dumps([PINS, tokenized.ids, endpoints]).encode()).hexdigest()
        path = cache/(fingerprint+".npy")
        if path.exists():
            x = torch.from_numpy(np.load(path))
        else:
            self.encoder()(torch.tensor([tokenized.ids]))
            x = self.hidden[0][indices]
            np.save(path, x.numpy())
        p = self.params
        hidden = (self.config.hidden_size,)
        h = F.layer_norm(x, hidden, p["scale"], eps=self.config.norm_eps)
        value, gate = F.linear(h, p["up"]).chunk(2, -1)
        x = x + F.linear(F.gelu(value)*gate, p["down"])
        states = F.layer_norm(x, hidden, p["final"], eps=self.config.norm_eps).mean(1)
        heads = [p[k] for k in ("boundary", "casing", "sound")]
        model = p["embedding"], None, None, None, p["profile"], heads, p["margin"]
        score(model, processor, tokenized.ids, states, matches, boundaries, observe)
