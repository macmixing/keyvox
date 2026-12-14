"""Choose the lowest shared thresholds with at least four full fixes per harm."""
import argparse
from itertools import product
import json
from pathlib import Path

import numpy as np

from dataset import save
from dev import RUN, captures, key, underlying
from judgments import Audit, indirect_cases
from replay_trials import ACTIONS, STEP, sweep, trials
from tune import selected


def safe(full, harmful):
    return full >= 4 * harmful


def observations(rows, audit):
    for row, bounds, result in trials(rows):
        counts = np.zeros((2, 2), dtype=np.int32)
        credited = set()
        for i, edit in enumerate(result["edits"]):
            verdict = audit.classify(row, result, i)
            fix = int(edit["fix"] == "casing")
            if verdict == "full":
                counts[fix, 0] += 1
                if fix:
                    credited.add(underlying(row, edit)["index"])
            elif verdict == "harmful":
                counts[fix, 1] += 1
        counts[1, 0] += sum(1 for _ in indirect_cases(row, result, credited))
        yield row["provider"], bounds, counts


def choose(events):
    # Each utterance contributes the same counts throughout a rectangular
    # region of the grid. Difference arrays avoid replaying millions of points.
    axes = [np.asarray(sorted({0, STEP, STEP+1} | {x for _, bounds, _ in events for x in bounds[i]}))
            for i in range(len(ACTIONS))]
    indices = [{v: j for j, v in enumerate(axis)} for axis in axes]
    shape = tuple(len(axis) for axis in axes)
    feasible = np.ones(shape, dtype=bool)
    fixes = np.zeros(shape, dtype=np.int32)
    remove, comma, casing = np.ix_(*axes)
    disabled = ((remove == STEP) & (comma == STEP), casing == STEP)
    for provider in {p for p, _, _ in events}:
        for fix in range(2):
            delta = np.zeros((2, *shape), dtype=np.int32)
            for p, bounds, counts in events:
                if p != provider:
                    continue
                for side in product((0, 1), repeat=len(ACTIONS)):
                    idx = tuple(index[b[s]] for index, b, s in zip(indices, bounds, side))
                    delta[(slice(None), *idx)] += (-1)**sum(side) * counts[fix]
            for i in range(1, delta.ndim):
                np.cumsum(delta, axis=i, out=delta)
            full, harmful = delta
            feasible &= safe(full, harmful) & ((full > 0) | disabled[fix])
            fixes += full
    cost = sum(np.ix_(*axes))
    # The right edge of every interval is exclusive.
    for i in range(len(ACTIONS)):
        feasible.swapaxes(i, 0)[-1] = False
    minimum = cost[feasible].min()
    feasible &= cost == minimum
    best = np.unravel_index(np.where(feasible, fixes, -1).argmax(), shape)
    limits = {k: int(axis[j])/STEP for k, axis, j in zip(ACTIONS, axes, best)}
    return dict(limits, sound_alike=1.)


def tune(rows):
    audit = Audit()
    events = list(observations(rows, audit))
    limits = choose(events)
    # Pending votes were counted optimistically as zero harms. Once the
    # minimum-cost point has complete votes, no lower point can become safe.
    audit.pending.clear()
    for row, bounds, result in trials(rows):
        if all(a <= round(limits[k]*STEP) < b for k, (a,b) in zip(ACTIONS, bounds)):
            for i in range(len(result["edits"])):
                audit.classify(row, result, i)
    print("Candidate", limits)
    audit.require_votes()
    difference = sum(selected(row["fp"], limits) != selected(row["w8"], limits) for row in rows)
    report = json.loads((RUN/"quantization.json").read_text())
    report["different_utterances"] = difference
    save(RUN/"quantization.json", report)
    save(RUN/"thresholds.json", limits)
    print(report)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sweep", type=Path)
    args = parser.parse_args()
    rows = json.loads((RUN/"proposals.json").read_text())
    if list(map(key, rows)) != list(map(key, captures())):
        raise ValueError("Invalid dev rows")
    if args.sweep:
        sweep(args.sweep, rows)
    tune(rows)
