"""Challenge sound ranking on unused source documents, independent of checkpoint selection."""
import json
import random

from dataset import DATA, LOCAL, PANEL, WINDOWS, save
from calibration import Budget
from candidates import load
from context_weights import ContextWeights
from labels import apply
from leakage import tokens
from overlap import Overlap
from select_text import SELECTED
from synthesize import Generator


def documents():
    with SELECTED.open() as lines:
        present = {(r["source"], r["id"]) for r in map(json.loads, lines)}
    with WINDOWS.open() as lines:
        for row in map(json.loads, lines):
            if (row["source"], row["id"]) in present:
                continue
            text = row["text"]
            if len(text.split()) >= 8 and len(text) <= 360:
                yield text


def substitutions():
    rng = random.Random(413)
    table, edges = load()
    counts = json.loads((LOCAL/"inventory.json").read_text())["counts"]
    generator = Generator(table, edges, counts, rng, ContextWeights())
    blocked = Overlap(PANEL)
    shapes = json.loads((DATA/"calibration.json").read_text())["training"]["shapes"]
    pairs = {tuple(map(int, k.split(":"))): v for k, v in shapes.items() if ":" in k}
    samples = list(documents())
    rng.shuffle(samples)
    for text in samples:
        pair = rng.choices(list(pairs), list(pairs.values()))[0]
        row = generator.sample(text, Budget(sounds=(pair,)))
        if row:
            try:
                blocked.check(tokens(row["text"]))
            except ValueError:
                continue
            if apply(row, edges, table) != text:
                raise ValueError("Validation replay failed")
            yield row


if __name__ == "__main__":
    from itertools import islice
    save(LOCAL.parent/"phase5/validation.json", list(islice(substitutions(), 2500)))
