"""Shared task logits and masked supervision over words."""
import mlx.core as mx
import mlx.nn as nn

from trained_heads import PROFILE


def heads(width):
    def linear(rows):
        return mx.random.normal((rows, width + PROFILE)) * 0.02

    return dict(profile=mx.ones((PROFILE,)), boundary=linear(3), casing=linear(4))


def logits(w, x):
    def project(x, name):
        matrix = w[name]
        return x @ matrix[:, :-PROFILE].T + w["profile"] @ matrix[:, -PROFILE:].T

    return project(x, "boundary"), project(x, "casing")


def objective(scores, batch):
    targets = (batch["labels"][:, 0], batch["labels"][:, 1])
    distill = "soft_words" in batch
    if distill:
        soft = mx.split(batch["soft_words"], [3], axis=-1)
    terms = []
    for i, (output, target) in enumerate(zip(scores, targets)):
        weights = mx.where(target < 0, 0., mx.where(target == 0, 1., [1., 3.][i]))
        loss = nn.losses.cross_entropy(output, mx.maximum(target, 0))
        if distill:
            temperature = 1.5
            log_p = nn.log_softmax(soft[i].astype(mx.float32)/temperature)
            log_q = nn.log_softmax(output/temperature)
            kl = mx.sum(mx.exp(log_p)*(log_p-log_q), axis=-1)
            loss = 0.6*loss + 0.4*temperature**2*kl
        terms.append(mx.sum(weights*loss)/mx.maximum(mx.sum(weights), 1.))
    return sum(terms), mx.stack(terms)
