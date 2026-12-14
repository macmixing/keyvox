"""Assign the most constrained requests first, consuming each base window once."""
from collections import Counter, defaultdict
import json

import numpy as np

from select_text import SELECTED as WINDOWS
from calibration import Budget
from labels import apply
from leakage import tokens
from opportunities import columns, features


def render(generator, blocked, text, request, *, prefer_context=False):
    result = generator.sample(text, request, prefer_context=prefer_context)
    if result is None:
        return None
    try:
        blocked.check(tokens(result["text"]))
        if apply(result, generator.lexicon, generator.heard.sequences) == text:
            return result
    except ValueError:
        # A new lexical context can change an edge apostrophe or form a
        # reference shingle. Leave the request pending for another window.
        return None


def assign(generator, blocked, offsets, sites, requests):
    names = {k: i for i, k in enumerate(columns())}
    groups = defaultdict(list)
    for request in requests:
        group = tuple(sorted(Counter(names[k] for k in features(request)).items()))
        groups[group].append(request)
    available = np.ones(len(offsets), dtype=bool)
    counts = np.ascontiguousarray(sites.T)

    def candidates(group):
        possible = available.copy()
        for column, needed in group:
            possible &= counts[column] >= needed
        return possible

    def priority(group):
        # Consider both the scarcity of a combination and the fraction of
        # the available pool needed to fill its quota.
        size = candidates(group).sum()
        return size / len(groups[group]) ** 0.5

    with WINDOWS.open("rb") as windows:
        for group in sorted(groups, key=priority):
            pending = groups[group]
            for prefer in (True, False):
                for i in np.flatnonzero(candidates(group)):
                    windows.seek(int(offsets[i]))
                    text = json.loads(windows.readline())["text"]
                    result = render(generator, blocked, text, pending[-1], prefer_context=prefer)
                    if result is not None:
                        available[i] = False
                        pending.pop()
                        yield dict(offset=int(offsets[i]), **result)
                        if not pending:
                            break
                if not pending:
                    break
            if pending:
                raise ValueError(f"Missing {len(pending)} placements for {pending[-1]}")
        for offset in offsets[available]:
            windows.seek(int(offset))
            text = json.loads(windows.readline())["text"]
            yield dict(offset=int(offset), **generator.sample(text, Budget()))


def additional(generator, blocked, pools, requests):
    """Use distinct corruptions of scarce targets, outside the base traversal."""
    emitted = set()
    with WINDOWS.open("rb") as windows:
        for request in requests:
            pair, = request.sounds
            for _ in range(10000):
                offset = generator.rng.choice(pools[pair])
                windows.seek(int(offset))
                row = json.loads(windows.readline())
                if row["source"] == "libriheavy":
                    continue
                result = render(generator, blocked, row["text"], request)
                if result and result["text"] not in emitted:
                    emitted.add(result["text"])
                    yield dict(offset=int(offset), **result)
                    break
            else:
                raise ValueError(f"Could not vary scarce pair {pair}")
