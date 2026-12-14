"""Replay every distinct combination of boundary and casing decisions per utterance."""
from itertools import product
import json
import math
from pathlib import Path
import subprocess
import tempfile

from dataset import ROOT, save
from dev import RUN, key, words
from labels import CASE
from tune import identity, limit

ACTIONS = ("boundary_remove", "boundary_comma", "casing")
STEP = 1000


def candidates(row):
    original = words(row["inlineText"])
    for edit in row["w8"]:
        if edit["fix"] == "sound":
            continue
        if edit["fix"] == "casing":
            word = original[edit["index"]]
            if CASE[edit["value"]](word) == word:
                continue
        yield edit


def intervals(edits, name):
    # Strict > makes ceil(score*STEP) the first rejecting grid point.
    cuts = {0, STEP+1}
    cuts.update(math.ceil(e["score"]*STEP) for e in edits if limit(e) == name)
    points = sorted(cuts)
    return list(zip(points, points[1:]))


def combinations(row):
    edits = list(candidates(row))
    for bounds in product(*(intervals(edits, name) for name in ACTIONS)):
        thresholds = {name: start/STEP for name, (start, _) in zip(ACTIONS, bounds)}
        group = [e for e in edits if e["score"] > thresholds[limit(e)]]
        if group:
            yield bounds, group


def sweep(executable, rows):
    runtime = RUN.parent/"runtime"
    requests = []
    for row in rows:
        groups = [group for _, group in combinations(row)]
        if groups:
            requests.append(dict(row, combinations=groups))
    with tempfile.TemporaryDirectory(dir=RUN) as temp:
        folder = Path(temp)
        config = json.loads((runtime/"tagger_config.json").read_text())
        config["thresholds"]["en"] = dict.fromkeys(ACTIONS, 0.) | {"sound_alike": 1.}
        save(folder/"tagger_config.json", config)
        for name in ("tagger-v1.kvdt", "sound-alike-groups-en.kvs", "tokenizer.bin"):
            (folder/name).symlink_to(runtime/name)
        save(folder/"inputs.json", requests)
        subprocess.run([executable, ROOT/"Tools/Models", folder/"inputs.json",
                        RUN/"combinations.json", folder], check=True)


def trials(rows):
    results = iter(json.loads((RUN/"combinations.json").read_text()))
    for row in rows:
        for bounds, expected in combinations(row):
            result = next(results)
            if (key(result) != key(row) or row["processedText"] != result["before"]
                    or sorted(map(identity, expected)) != sorted(map(identity, result["edits"]))):
                raise ValueError(f"Trial replay mismatch on {key(row)}")
            yield row, bounds, result
    if next(results, None) is not None:
        raise ValueError("Extra replay trials")
