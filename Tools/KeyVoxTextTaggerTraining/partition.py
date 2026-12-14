"""Split shuffled source offsets across independent workers and write training rows."""
import random

import numpy as np

from dataset import PANEL
from calibration import CONFIG, budgets, calibrate, copies_per_partition, dev, inline_errors
from candidates import load
from context_weights import ContextWeights
from measurement import profile
from opportunities import columns, inventory, offsets
from overlap import Overlap
from placement import additional, assign
from shards import encode, write
from synthesize import Generator


def jobs(sites):
    count = CONFIG["partitions"]
    order = np.random.default_rng(CONFIG["seed"]).permutation(len(sites))
    support = dict(zip(columns(), np.count_nonzero(sites, axis=0).tolist()))
    rates, _, _, _ = dev()
    affected = len(list(budgets(inline_errors(rates))))
    copies = copies_per_partition(len(sites), affected)
    for i, indices in enumerate(np.array_split(order, count)):
        yield i, indices, sites[indices], support, copies


def produce(job):
    i, indices, sites, support, copies = job
    index = inventory()
    starts = offsets(index)
    rng = random.Random(CONFIG["seed"] + i)
    rates, shapes, _, _ = dev()
    base, extra = calibrate(inline_errors(rates), inline_errors(shapes), rng, support, copies, CONFIG["partitions"])
    generator = Generator(*load(), index["counts"], rng, ContextWeights())
    blocked = Overlap(PANEL)
    rows = assign(generator, blocked, starts[indices], sites, base)
    return write_part(i, rows, base, rng), extra


def produce_additional(sites, requests):
    index = inventory()
    starts = offsets(index)
    scarce = {b.sounds[0] for b in requests}
    pools = {p: starts[sites[:, col] > 0] for col, p in enumerate(columns()) if p in scarce}
    i = CONFIG["partitions"]
    rng = random.Random(CONFIG["seed"] + i)
    generator = Generator(*load(), index["counts"], rng, ContextWeights())
    rows = additional(generator, Overlap(PANEL), pools, requests)
    return write_part(i, rows, requests, rng)


def write_part(i, rows, requests, rng):
    encoded = []
    for n, row in enumerate(rows, 1):
        encoded.append(encode(row))
        if n % 50000 == 0:
            print(i, n, flush=True)
    shards = write(encoded, rng)
    print(i, len(encoded), "written", flush=True)
    return shards, profile(requests)
