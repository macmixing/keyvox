"""Measure support for each labeled sound error without feeding individual examples to training."""
from collections import Counter
import json

import numpy as np

from dev import captures, words, anchors
from examples import DATA, RUN, TABLE, manifest, read_table
from export import matches_for
from index_table import vocabulary
from phrases import spans
from labels import before
from alignment import ellipsis
from table import LIMIT


def training_counts(table):
    counts = np.zeros(len(table)*(LIMIT+1), dtype=np.int64)
    for shard in manifest():
        with np.load(RUN/(shard["sha256"]+".npz")) as data:
            sound = data["sound"]
        updated = sound[sound[:, 3] != 0]
        np.add.at(counts, updated[:, 2]*(LIMIT+1)+updated[:, 3], 1)
    assert counts.sum() == json.loads((DATA/"calibration.json").read_text())["training"]["fixes"]["sound"]
    return counts.reshape(len(table), LIMIT+1)


def dev_targets(table):
    indices = {heard: i for i, heard in enumerate(table)}
    edges = set(vocabulary())
    for row in captures():
        text = row["inlineText"]
        parts = list(spans(text, edges))
        matched = {(a, b): heard for a, b, heard, _ in matches_for(text, parts, table)
                   if not ellipsis(before(text, parts, a))}
        mapping = dict(anchors(words(row["processedText"]), words(text)))
        for e in row["errors"]:
            if e["fix"] != "sound":
                continue
            i = e["index"]
            width = e["heard_count"]
            a = mapping.get(i, -1)
            heard = matched.get((a, a+width))
            target = " ".join(e["intended"]).replace("’", "'")
            if a < 0 or any(mapping.get(i+j) != a+j for j in range(width)):
                yield row["provider"], None, "unaligned"
            elif not heard or target not in table[heard]:
                yield row["provider"], None, "missing"
            else:
                yield row["provider"], (indices[heard], table[heard].index(target)+1), None


def support():
    table = read_table(TABLE)
    counts = training_counts(table)
    report = Counter()
    for provider, target, reason in dev_targets(table):
        report[provider, reason or ("seen" if counts[target] else "unseen")] += 1
    print(report)


if __name__ == "__main__":
    support()
