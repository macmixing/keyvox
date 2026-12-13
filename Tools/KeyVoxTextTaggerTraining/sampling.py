"""Draw eligible clean windows, preserving the requested edit budget on retries."""
from collections import Counter
import json

from calibration import Budget, CONFIG
from dataset import WINDOWS
from leakage import tokens


def draw(generator, inventory, requests, blocked, word_budget=None):
    rng = generator.rng
    offsets, rare = inventory["offsets"], inventory["locations"]
    lengths = sorted(map(int, offsets))
    used, emitted = set(), set()
    totals = Counter()
    clean = round(len(requests) * CONFIG["clean_fraction"] / (1 - CONFIG["clean_fraction"]))
    schedule = sorted(requests, key=lambda b: -sum(b.counts())) + [Budget()] * clean
    with WINDOWS.open("rb") as windows:
        for index, request in enumerate(schedule):
            if index % 1000 == 0:
                print(index, "of", len(schedule), totals.total(), "words", flush=True)
            remaining = len(schedule) - index
            mean = (word_budget - totals.total()) / remaining if word_budget else 60
            pools = [rare["%d:%d" % p] for p in request.sounds if "%d:%d" % p in rare]
            pool = min(pools, key=len) if pools else None
            for attempt in range(10000):
                if pool:
                    offset = rng.choice(pool)
                else:
                    # Use a wide length range, reserving the last clean rows to
                    # close the exact random-dev word exposure.
                    spread = min(55, remaining - 1, mean - lengths[0], lengths[-1] - mean)
                    length = round(mean + rng.uniform(-spread, spread))
                    if attempt >= 40 and index < len(requests):
                        length = rng.choice(lengths)
                    offset = rng.choice(offsets[str(length)])
                if offset in used and (not pool or attempt < len(pool)):
                    continue
                windows.seek(offset)
                row = json.loads(windows.readline())
                source, text = row["source"], row["text"]
                seq = tokens(text)
                if source == "libriheavy" and (totals[source] + len(seq)) * 100 > (totals.total() + len(seq)) * 15:
                    continue
                result = generator.sample(text, request)
                if result is None or result["text"] in emitted:
                    continue
                try:
                    blocked.check(tokens(result["text"]))
                except ValueError:
                    continue
                totals[source] += len(seq)
                used.add(offset)
                emitted.add(result["text"])
                yield dict(offset=offset, **result)
                break
            else:
                raise ValueError(f"No eligible window for {request} after {index} samples")
    if word_budget and totals.total() != word_budget:
        raise ValueError("Wrong word exposure")
