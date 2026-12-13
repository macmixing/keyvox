"""Build joint edit budgets without transferring provider or reference text."""
from collections import Counter, defaultdict
from dataclasses import dataclass
import json

from dataset import DATA, MANIFEST, PANEL, digest
from inputs import words
from alignment import gaps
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
        return len(self.boundaries), len(self.cases) + sum(b[3] for b in self.boundaries), len(self.sounds)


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
                boundaries.append((r["action"], r["location"], mark, paired))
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
    # Place scarce pairs alone. If even the entire eligible pool cannot
    # supply the quota, give each repeat two independent casing changes.
    slots = defaultdict(list)
    for i, batch in enumerate(batches):
        if not batch.boundaries and len(batch.sounds) == 1:
            slots[batch.cases].append(i)
    selected, extra = {}, set()
    regular = []
    counts = Counter(sounds)
    for pair in sounds:
        available = support[pair]
        required = counts[pair] * partitions
        if available < required or available < max(support.values()) / 20:
            repeat = available < required
            cases = ("lowercase", "lowercase") if repeat else ()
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


def calibrate(rates, shapes, rng, support, repetitions, partitions=1):
    # Replicate whole affected provider recordings, including split/case links.
    templates = list(budgets(rates)) * repetitions
    model = list(budgets(shapes))
    totals = tuple(map(sum, zip(*(b.counts() for b in templates))))
    boundaries = allocate((v[:3] for b in model for v in b.boundaries), totals[0], rng)
    targeted = [v for b in model for v in b.sounds]
    supported = set(targeted)
    missing = [v for b in templates for v in b.sounds if v not in supported]
    sounds = allocate(targeted, totals[2] - len(missing), rng) + missing
    cases = allocate((v for b in model for v in
                      (*b.cases, *("lowercase" for x in b.boundaries if x[3]))), totals[1], rng)
    paired = sum(x[3] for b in templates for x in b.boundaries)
    if cases.count("lowercase") < paired:
        raise ValueError("Insufficient lowercase targets for paired splits")
    other = [v for v in cases if v != "lowercase"]
    other += ["lowercase"] * (cases.count("lowercase") - paired)
    rng.shuffle(other)
    rng.shuffle(templates)
    batches = [Budget(tuple((*boundaries.pop(), x[3]) for x in b.boundaries),
                      tuple(other.pop() for _ in b.cases), b.sounds) for b in templates]
    return assign_sounds(batches, sounds, support, partitions, rng)
