"""Resolve identical inline inputs across all partitions without losing a budget."""
from collections import defaultdict
import hashlib
import json
import random

from dataset import PANEL
from select_text import SELECTED as WINDOWS
from calibration import Budget, CONFIG
from candidates import load
from context_weights import ContextWeights
from measurement import measured
from opportunities import inventory
from overlap import Overlap
from placement import render
from shards import encode, read, write
from synthesize import Generator


def fingerprint(row):
    # The encoder never sees paragraph metadata.
    return hashlib.sha256(row["text"].encode()).digest()


def clean(row):
    return (not row["sound"] and all(label == "keep" for _, label in row["boundary"])
            and all(label in (None, "keep") for label in row["casing"]))


def identities(shard):
    return [(fingerprint(row), clean(row)) for row in read(shard)]


def conflicts(groups):
    seen = {}
    replace = defaultdict(list)
    for shard, records in enumerate(groups):
        for i, (key, unchanged) in enumerate(records):
            if key in seen:
                if not unchanged:
                    replace[shard].append(i)
                    continue
                other, index = seen[key]
                replace[other].append(index)
            seen[key] = shard, i
    return set(seen), replace


def resolve(rows, indices, occupied, generator, blocked, corpus):
    donors = [i for i, row in enumerate(rows) if clean(row)]
    for i in indices:
        row = rows[i]
        if clean(row):
            raise ValueError("Duplicate clean corpus input")
        budget = measured(row, generator.lexicon)
        corpus.seek(row["offset"])
        source = json.loads(corpus.readline())["text"]
        # Prefer a different site or form on the same original. When the
        # edit is forced, transfer its entire budget to an unused clean row.
        for _ in range(16):
            candidate = render(generator, blocked, source, budget)
            if candidate and fingerprint(candidate) not in occupied:
                rows[i] = dict(offset=row["offset"], **candidate)
                break
        else:
            original = generator.sample(source, Budget())
            if fingerprint(original) in occupied:
                raise ValueError("Cannot restore a unique clean input")
            for j in donors:
                donor = rows[j]
                candidate = render(generator, blocked, donor["text"], budget)
                if candidate and fingerprint(candidate) not in occupied:
                    rows[i] = dict(offset=row["offset"], **original)
                    rows[j] = dict(offset=donor["offset"], **candidate)
                    occupied.add(fingerprint(original))
                    donors.remove(j)
                    break
            else:
                raise ValueError(f"No alternate placement for {budget}")
        occupied.add(fingerprint(candidate))


def deduplicate(parts, pool):
    shards = [s for group, _ in parts for s in group]
    occupied, replace = conflicts(pool.map(identities, shards))
    if not replace:
        return
    rng = random.Random(CONFIG["seed"])
    generator = Generator(*load(), inventory()["counts"], rng, ContextWeights())
    blocked = Overlap(PANEL)
    with WINDOWS.open("rb") as corpus:
        for k, indices in replace.items():
            rows = list(read(shards[k]))
            resolve(rows, indices, occupied, generator, blocked, corpus)
            updated, = write(list(map(encode, rows)), rng)
            shards[k].update(updated)
    print(sum(map(len, replace.values())), "duplicate inputs reassigned", flush=True)
