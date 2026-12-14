"""Build joint edit budgets without transferring provider or reference text."""
from collections import Counter, defaultdict
from dataclasses import dataclass
import json

from dataset import DATA, MANIFEST, PANEL, digest
from inputs import words
from alignment import anchors, gaps
from evaluation import references

CONFIG = json.loads((DATA / "corruption.json").read_text())


def dev():
    expanded, complete = [], []
    for folder, dest in (("expanded", expanded), ("random", complete)):
        name = folder + "/errors.json"
        path = PANEL.parent / name
        if digest(path) != MANIFEST[name]:
            raise ValueError(f"Unexpected {folder} errors")
        dest.extend(json.loads(path.read_text()))
    gold = references(PANEL, "dev")
    with (PANEL / "dev.jsonl").open() as lines:
        selection = {r["id"]: r["selection"] for r in map(json.loads, lines)}
    for row in complete:
        if selection[row["id"]] != row["selection"] or gold[row["id"]] != row["gold"]:
            raise ValueError("Error outside verified dev split")

    def identity(row):
        return json.dumps({k: v for k, v in row.items() if k != "selection"}, sort_keys=True)

    if Counter(map(identity, expanded)) - Counter(map(identity, complete)):
        raise ValueError("Expanded errors missing from complete dev panel")
    rates = [r for r in complete if r["selection"] == CONFIG["rates"]]
    shapes = [r for r in complete if r["selection"] == CONFIG["shapes"]]
    exposure = sum(len(words(text)) for i, text in gold.items() if selection[i] == CONFIG["rates"])
    return rates, shapes, expanded, exposure * len({r["provider"] for r in rates})


@dataclass(frozen=True)
class Budget:
    boundaries: tuple = ()
    cases: tuple = ()
    sounds: tuple = ()

    def counts(self):
        return len(self.boundaries), len(self.cases) + sum(b[3] is True for b in self.boundaries), len(self.sounds)


def inline_errors(rows):
    # Phase 1 labels address processed text. A raw lowercase continuation
    # needs only the gap repair, even when sentence normalization capitalized it.
    inputs = {}
    for row in rows:
        uid = row["id"]
        if uid not in inputs:
            pair = json.loads((PANEL/"capture"/(uid+".json")).read_text())
            if not all(r["split"] == "dev" and r["id"] == uid for r in pair):
                raise ValueError("Non-dev capture")
            inputs[uid] = {}
            for capture in pair:
                source = words(capture["inlineText"])
                mapping = dict(anchors(words(capture["processedText"]), source))
                inputs[uid][capture["provider"]] = source, mapping
        if row["fix"] == "sound":
            yield row
            continue
        source, mapping = inputs[uid][row["provider"]]
        word = source[mapping[row["index"]]]
        if row["fix"] == "casing" and word == row["intended"]:
            continue
        yield dict(row, raw_lower=word.islower())


def budgets(rows):
    groups = defaultdict(list)
    for row in rows:
        groups[row["provider"], row["id"]].append(row)
    for group in groups.values():
        cases = {r["index"]: r["action"] for r in group if r["fix"] == "casing"}
        boundaries, sounds = [], []
        for r in group:
            if r["fix"] == "boundary":
                mark = ("." if r["action"] == "replace_with_comma"
                        else gaps(r["output"])[r["index"]].strip())
                paired = cases.get(r["index"]) == "lowercase"
                if paired:
                    del cases[r["index"]]
                # None denotes a continuation already in lowercase on input.
                boundaries.append((r["action"], r["location"], mark, None if r.get("raw_lower") else paired))
            if r["fix"] == "sound":
                sounds.append((r["heard_count"], r["intended_count"]))
        yield Budget(tuple(boundaries), tuple(cases.values()), tuple(sounds))


def allocate(values, total, rng):
    """Largest remainders keep every cell within one example of its target."""
    weights = Counter(values)
    mass = weights.total()
    result = []
    for label, n in weights.items():
        result.extend([label] * (n * total // mass))
    order = sorted(weights, key=lambda k: -(weights[k] * total % mass))
    result.extend(order[:total - len(result)])
    rng.shuffle(result)
    return result


def assign_sounds(batches, sounds, support, partitions, rng):
    # The smallest pools need the greatest number of distinct variants.
    # Allocate their repeats the richest available lowercase budgets first.
    slots = defaultdict(list)
    for i, batch in enumerate(batches):
        if not batch.boundaries and len(batch.sounds) == 1:
            slots[batch.cases].append(i)
    selected, extra = {}, set()
    regular = []
    counts = Counter(sounds)
    repeats = sorted((cases for cases in slots if len(cases) >= 2 and set(cases) == {"lowercase"}),
                     key=len, reverse=True)
    for pair in sorted(sounds, key=lambda pair: support[pair]):
        available = support[pair]
        required = counts[pair] * partitions
        if available < required or available < max(support.values()) / 20:
            repeat = available < required
            cases = next(c for c in repeats if slots[c]) if repeat else ()
            i = slots[cases].pop()
            selected[i] = pair
            if repeat:
                extra.add(i)
        else:
            regular.append(pair)
    rng.shuffle(regular)
    base, supplementary = [], []
    for i, b in enumerate(batches):
        pairs = (selected[i],) if i in selected else tuple(regular.pop() for _ in b.sounds)
        (supplementary if i in extra else base).append(Budget(b.boundaries, b.cases, pairs))
    return base, supplementary


def copies_per_partition(windows, affected):
    return round(windows * (1 - CONFIG["clean_fraction"]) / affected / CONFIG["partitions"])


def calibrate(rates, shapes, rng, support, repetitions, partitions=1):
    # Replicate whole affected provider recordings, including split/case links.
    templates = list(budgets(rates)) * repetitions
    model = list(budgets(shapes))
    totals = tuple(map(sum, zip(*(b.counts() for b in templates))))
    # A targeted split can only fill a slot with the same casing requirement.
    # Keep induced capitals, genuine capitals and raw lowercase distinct.
    slots = Counter(v[3] for b in templates for v in b.boundaries)
    boundaries = {}
    for pairing, count in slots.items():
        choices = [v for b in model for v in b.boundaries if v[3] is pairing]
        if not choices:
            raise ValueError("Missing targeted boundary pairing")
        boundaries[pairing] = allocate(choices, count, rng)
    targeted = [v for b in model for v in b.sounds]
    supported = set(targeted)
    missing = [v for b in templates for v in b.sounds if v not in supported]
    sounds = allocate(targeted, totals[2] - len(missing), rng) + missing
    other = allocate((v for b in model for v in b.cases), sum(len(b.cases) for b in templates), rng)
    rng.shuffle(templates)
    batches = [Budget(tuple(boundaries[v[3]].pop() for v in b.boundaries),
                      tuple(other.pop() for _ in b.cases), b.sounds) for b in templates]
    return assign_sounds(batches, sounds, support, partitions, rng)
