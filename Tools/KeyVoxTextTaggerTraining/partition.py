"""Split shuffled source offsets across independent workers and write training rows."""
import random

import numpy as np

from dataset import PANEL
from calibration import CONFIG, budgets, calibrate, dev, inline_errors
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
    copies = round(len(sites) * (1 - CONFIG["clean_fraction"]) / affected / count)
    for i, indices in enumerate(np.array_split(order, count)):
        yield i, indices, sites[indices], support, copies
    yield count, None, sites, support, copies


def produce(job):
    i, indices, sites, support, copies = job
    index = inventory()
    starts = offsets(index)
    rng = random.Random(CONFIG["seed"] + i)
    rates, shapes, _, _ = dev()
    base, extra = calibrate(inline_errors(rates), inline_errors(shapes), rng, support, copies, CONFIG["partitions"])
    generator = Generator(*load(), index["counts"], rng, ContextWeights())
    blocked = Overlap(PANEL)
    if indices is None:
        scarce = {b.sounds[0] for b in extra}
        pools = {p: starts[sites[:, col] > 0] for col, p in enumerate(columns()) if p in scarce}
        requests = extra * CONFIG["partitions"]
        rows = additional(generator, blocked, pools, requests)
    else:
        requests = base
        rows = assign(generator, blocked, starts[indices], sites, requests)
    encoded = []
    for n, row in enumerate(rows, 1):
        encoded.append(encode(row))
        if n % 50000 == 0:
            print(i, n, flush=True)
    shards = write(encoded, rng)
    print(i, len(encoded), "written", flush=True)
    return shards, profile(requests)
