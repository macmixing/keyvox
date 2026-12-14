"""Build joint edit budgets without transferring provider or reference text."""
from collections import Counter, defaultdict
from dataclasses import dataclass
import json

from dataset import DATA, MANIFEST, PANEL, digest
from inputs import words
from alignment import anchors, gaps
from evaluation import references
from labels import FIXES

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

    def counts(self):
        return len(self.boundaries), len(self.cases) + sum(b[3] is True for b in self.boundaries)


def inline_errors(rows):
    # Phase 1 labels address processed text. A raw lowercase continuation
    # needs only the gap repair, even when sentence normalization capitalized it.
    inputs = {}
    for row in rows:
        if row["fix"] not in FIXES:
            continue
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
        source, mapping = inputs[uid][row["provider"]]
        word = source[mapping[row["index"]]]
        if row["fix"] == "casing" and word == row["intended"]:
            continue
        yield dict(row, raw_lower=word.islower())


def budgets(rows):
    groups = defaultdict(list)
    for row in rows:
        if row["fix"] in FIXES:
            groups[row["provider"], row["id"]].append(row)
    for group in groups.values():
        cases = {r["index"]: r["action"] for r in group if r["fix"] == "casing"}
        boundaries = []
        for r in group:
            if r["fix"] == "boundary":
                mark = ("." if r["action"] == "replace_with_comma"
                        else gaps(r["output"])[r["index"]].strip())
                paired = cases.get(r["index"]) == "lowercase"
                if paired:
                    del cases[r["index"]]
                # None denotes a continuation already in lowercase on input.
                boundaries.append((r["action"], r["location"], mark, None if r.get("raw_lower") else paired))
        yield Budget(tuple(boundaries), tuple(cases.values()))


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


def copies_per_partition(windows, affected):
    return round(windows * (1 - CONFIG["clean_fraction"]) / affected / CONFIG["partitions"])


def calibrate(rates, shapes, rng, repetitions):
    # Replicate whole affected provider recordings, including split/case links.
    templates = list(budgets(rates)) * repetitions
    model = list(budgets(shapes))
    # A targeted split can only fill a slot with the same casing requirement.
    # Keep induced capitals, genuine capitals and raw lowercase distinct.
    slots = Counter(v[3] for b in templates for v in b.boundaries)
    boundaries = {}
    for pairing, count in slots.items():
        choices = [v for b in model for v in b.boundaries if v[3] is pairing]
        if not choices:
            raise ValueError("Missing targeted boundary pairing")
        boundaries[pairing] = allocate(choices, count, rng)
    other = allocate((v for b in model for v in b.cases), sum(len(b.cases) for b in templates), rng)
    rng.shuffle(templates)
    return [Budget(tuple(boundaries[v[3]].pop() for v in b.boundaries),
                   tuple(other.pop() for _ in b.cases)) for b in templates]
