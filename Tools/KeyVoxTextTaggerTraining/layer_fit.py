"""Fit a small output layer on frozen encoder outputs and score examples with it."""
import numpy as np
import torch
from torch.nn import functional as F

from reference import WIDTH, w8_rows

EPOCHS, RATE, WEIGHT_DECAY, INPUT_DROPOUT, HIDDEN_DROPOUT = 30, 1e-3, 1.0, 0.2, 0.6
DEVICE = "mps" if torch.backends.mps.is_available() else "cpu"


def quantize_w8(weight):
    """The weights as the exported file holds them."""
    rows, scale = w8_rows(weight)
    return rows * scale[:, None]


def logits(layers, word, inputs, *, training=False):
    base, up, down = layers
    hidden = F.silu(F.linear(F.dropout(inputs, INPUT_DROPOUT, training), up))
    return F.linear(word, base) + F.linear(F.dropout(hidden, HIDDEN_DROPOUT, training), down)


def word_inputs(inputs):
    """The base layer reads the word itself and the constant."""
    return torch.cat((inputs[:, :WIDTH], inputs[:, -1:]), dim=1)


def fit(examples, classes, hidden, batch, seed):
    """Trains the base, up and down layers from scratch."""
    torch.manual_seed(seed)
    inputs = torch.from_numpy(examples.inputs).to(DEVICE)
    labels = torch.from_numpy(examples.labels).to(DEVICE)
    up = (torch.randn(hidden, inputs.shape[1]) / inputs.shape[1] ** 0.5).to(DEVICE).requires_grad_()
    down = (torch.randn(classes, hidden) / hidden ** 0.5).to(DEVICE).requires_grad_()
    base = torch.zeros(classes, WIDTH + 1, device=DEVICE, requires_grad=True)
    layers = [base, up, down]
    optimizer = torch.optim.AdamW(layers, lr=RATE, weight_decay=WEIGHT_DECAY)
    steps = EPOCHS * -(-len(labels) // batch)
    schedule = torch.optim.lr_scheduler.OneCycleLR(optimizer, RATE, total_steps=steps + 1, pct_start=0.15)
    for _ in range(EPOCHS):
        for rows in torch.randperm(len(labels)).to(DEVICE).split(batch):
            x = inputs[rows]
            scores = logits(layers, word_inputs(x), x, training=True)
            loss = F.cross_entropy(scores, labels[rows])
            optimizer.zero_grad()
            loss.backward()
            optimizer.step()
            schedule.step()
    return [layer.detach().cpu() for layer in layers]


@torch.inference_mode()
def probabilities(examples, layers):
    """The class probabilities of each example under exact W8A32 quantization."""
    quantized = [quantize_w8(layer) for layer in layers]
    parts = torch.from_numpy(examples.inputs).split(1 << 16)
    return torch.cat([logits(quantized, word_inputs(part), part).softmax(1) for part in parts]).numpy()


def edit_scores(examples, layers):
    """The chance that each example needs an edit."""
    return 1 - probabilities(examples, layers)[:, 0]


def merged(parts):
    """One layer that gives the average of several."""
    bases, ups, downs = zip(*parts, strict=True)
    return [sum(bases) / len(parts), torch.cat(ups), torch.cat(downs, dim=1) / len(parts)]
