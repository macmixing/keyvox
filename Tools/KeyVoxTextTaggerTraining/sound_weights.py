"""Balance synthetic sound labels using only aggregate dev feature distributions."""
import json
import numpy as np
from rapidfuzz.distance import Levenshtein

from coverage import dev_targets, training_counts
from examples import LOCAL, RUN, TABLE, read_table
from contexts import sound_features


def features(counts, heard, intended, rank):
    attrs = sound_features(counts, heard, intended)
    distance = Levenshtein.normalized_distance(heard.casefold(), intended.casefold())
    return (attrs["ratio"], min(4, int(5*distance)), attrs["target"], attrs["heard"],
            attrs["same_case"], attrs["contraction"], min(3, rank-1))


def balance(synthetic, observed, mass):
    # Iterative proportional fitting on marginal histograms. Never use a
    # lexical pair or its dev occurrence count as a training weight.
    w = np.ones(len(mass))
    total = mass.sum()
    for _ in range(12):
        for labels, reference in zip(synthetic.T, observed.T, strict=True):
            bins = max(labels.max(), reference.max())+1
            goal = np.bincount(reference, minlength=bins)+1
            current = np.bincount(labels, weights=w*mass, minlength=bins)
            factor = goal/goal.sum() * total / np.maximum(current, 1.)
            w = np.clip(w * factor[labels], 1/12, 12)
    return w * (total / (mass @ w))


def build():
    corpus = json.loads((LOCAL/"inventory.json").read_text())["counts"]
    table = read_table(TABLE)
    amounts = training_counts(table)
    items = list(table.items())

    def profile(index, rank):
        heard, choices = items[index]
        return features(corpus, heard, choices[rank-1], rank)

    observed = np.asarray([profile(*target) for _, target, _ in dev_targets(table) if target])
    amounts[:, 0] = 0
    indices = np.nonzero(amounts)
    synthetic = np.asarray([profile(i, j) for i, j in zip(*indices)])
    weights = np.ones_like(amounts, dtype=np.float32)
    weights[indices] = balance(synthetic, observed, amounts[indices])
    np.save(RUN/"sound-weights.npy", weights)
    print(len(observed), amounts.sum(), len(synthetic), weights.min(), weights.max())


if __name__ == "__main__":
    build()
