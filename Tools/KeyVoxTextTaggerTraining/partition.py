"""Split shuffled source offsets across independent workers and write training rows."""
import random

import numpy as np

from dataset import PANEL
from calibration import CONFIG, budgets, calibrate, copies_per_partition, dev, inline_errors
from context_weights import ContextWeights
from index_table import vocabulary
from measurement import profile
from opportunities import inventory, offsets
from overlap import Overlap
from placement import assign
from shards import encode, write
from synthesize import Generator


def jobs(sites):
    count = CONFIG["partitions"]
    order = np.random.default_rng(CONFIG["seed"]).permutation(len(sites))
    rates, _, _, _ = dev()
    affected = len(list(budgets(inline_errors(rates))))
    copies = copies_per_partition(len(sites), affected)
    for i, indices in enumerate(np.array_split(order, count)):
        yield i, indices, sites[indices], copies


def produce(job):
    i, indices, sites, copies = job
    starts = offsets(inventory())
    rng = random.Random(CONFIG["seed"] + i)
    rates, shapes, _, _ = dev()
    requests = calibrate(inline_errors(rates), inline_errors(shapes), rng, copies)
    generator = Generator(set(vocabulary()), rng, ContextWeights())
    rows = assign(generator, Overlap(PANEL), starts[indices], sites, requests)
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
