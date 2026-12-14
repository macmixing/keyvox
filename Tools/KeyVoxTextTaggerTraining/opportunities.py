"""Index possible edit types by clean window before assigning joint budgets."""
from concurrent.futures import ProcessPoolExecutor
import json
import numpy as np

from dataset import DATA, LOCAL, PANEL, TABLE, check_inputs, digest
from select_text import SELECTED as WINDOWS, INDEX
from calibration import budgets, dev
from candidates import Index, invert, load
from leakage import tokens
from overlap import Overlap
from phrases import spans
from synthesize import casing_options, pause_sites, sound_sites


def features(budget):
    yield from budget.cases
    for action, _, _, paired in budget.boundaries:
        yield action, paired is not False
    yield from budget.sounds


def columns():
    rates, shapes, _, _ = dev()
    return list(dict.fromkeys(f for b in budgets(rates + shapes) for f in features(b)))


def inventory():
    manifest = json.loads((DATA / "inventory.json").read_text())
    path = LOCAL / "inventory.json"
    if digest(path) != manifest["inventory_sha256"] or digest(TABLE) != manifest["table_sha256"]:
        raise ValueError("Rebuild the English inventory")
    selected = json.loads(INDEX.read_text())
    positions = LOCAL / "selected-offsets.json"
    if digest(positions) != selected["offsets_sha256"] or digest(WINDOWS) != selected["selected_sha256"]:
        raise ValueError("Unverified selection")
    data = json.loads(path.read_text())
    data["offsets"] = json.loads(positions.read_text())
    return data


def offsets(index):
    return np.sort(np.fromiter((n for seq in index["offsets"].values() for n in seq), dtype=np.int64))


def scan(chunk):
    table, lexicon = load()
    names = {name: i for i, name in enumerate(columns())}
    targets = {}
    for target, alternatives in invert(table).items():
        pairs = {(heard.count(" ") + 1, target.count(" ") + 1) for heard in alternatives}
        if pairs & names.keys():
            targets[target] = [names[pair] for pair in pairs if pair in names]
    del table
    index = Index(targets)
    blocked = Overlap(PANEL)
    data = np.zeros((len(chunk), len(names)), dtype=np.uint8)
    previous, tail = None, ()
    with WINDOWS.open("rb") as windows:
        windows.seek(int(chunk[0]))
        for offset, counts in zip(chunk, data):
            if windows.tell() != offset:
                raise ValueError("Unexpected window offset")
            row = json.loads(windows.readline())
            text = row["text"]
            doc = row["source"], row["id"]
            seq = tokens(text)
            joined = tail + seq if previous == doc else seq
            blocked.check(joined)
            previous, tail = doc, joined[-7:]
            parts = list(spans(text, lexicon))
            for _, action, _ in casing_options(text, parts, ()):
                counts[names[action]] += 1
            for _, action, paired in pause_sites(text, parts, ()):
                counts[names[action, paired]] += 1
            for _, _, target in sound_sites(index, text, parts):
                for col in targets[target]:
                    counts[col] += 1
    return data


def build_index(workers):
    check_inputs()
    starts = offsets(inventory())
    chunks = np.array_split(np.arange(len(starts)), workers)
    # Each window has at least five words. Include two preceding windows
    # at worker boundaries to cover every cross-window eight-gram.
    jobs = [starts[max(0, c[0]-2):c[-1]+1] for c in chunks]
    with ProcessPoolExecutor(max_workers=workers) as pool:
        data = np.concatenate([a[-len(c):] for c, a in zip(chunks, pool.map(scan, jobs))])
    print(dict(zip(columns(), np.count_nonzero(data, axis=0).tolist())), flush=True)
    return data
