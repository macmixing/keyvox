"""Shared task logits and masked supervision over words and complete candidate spans."""
import mlx.core as mx
import mlx.nn as nn

from reference import EMBED, PROFILE, VOCAB


def heads(width):
    def linear(rows):
        return mx.random.normal((rows, width + PROFILE)) * 0.02

    return dict(embedding=mx.random.normal((VOCAB, EMBED))*0.35, profile=mx.ones((PROFILE,)),
                boundary=linear(3), casing=linear(4), sound=linear(EMBED), margin=mx.array([2.0]))


def fold(rows, owners, coefficients, count):
    return mx.zeros((count, rows.shape[-1])).at[owners].add(rows * coefficients[:, None])


def logits(w, x, batch):
    def project(x, name):
        matrix = w[name]
        return x @ matrix[:, :-PROFILE].T + w["profile"] @ matrix[:, -PROFILE:].T

    pooled = fold(x[batch["indices"]], batch["span"], batch["decay"], len(batch["target"]))
    q = project(pooled, "sound")
    phrases = fold(w["embedding"][batch["tokens"]], batch["owners"], batch["scales"], len(batch["valid"]))
    choices = batch["choices"]
    sound = mx.sum(q[:, None, :] * phrases[choices], axis=-1) * EMBED**-0.5
    sound = sound + (mx.arange(choices.shape[1]) == 0) * w["margin"]
    sound = mx.where(batch["valid"][choices], sound, -1e4)
    return project(x, "boundary"), project(x, "casing"), sound


def objective(scores, batch):
    targets = (batch["labels"][:, 0], batch["labels"][:, 1], batch["target"])
    distill = "soft_words" in batch
    if distill:
        soft = (*mx.split(batch["soft_words"], [3], axis=-1), batch["soft_spans"])
    terms = []
    for i, (output, target) in enumerate(zip(scores, targets)):
        weights = mx.where(target < 0, 0., mx.where(target == 0, 1., [1., 3., 5.][i]))
        if i == 2:
            weights = weights * batch["sound_weight"]
        loss = nn.losses.cross_entropy(output, mx.maximum(target, 0))
        if distill:
            temperature = 1.5
            log_p = nn.log_softmax(soft[i].astype(mx.float32)/temperature)
            log_q = nn.log_softmax(output/temperature)
            kl = mx.sum(mx.exp(log_p)*(log_p-log_q), axis=-1)
            loss = 0.6*loss + 0.4*temperature**2*kl
        terms.append(mx.sum(weights*loss)/mx.maximum(mx.sum(weights), 1.))
    return sum(terms), mx.stack(terms)
