"""Reopen hashed shards, replay both text variants and account for every source."""
from collections import Counter

import numpy as np
import json

from dataset import PANEL
from select_text import SELECTED as WINDOWS
from calibration import CONFIG
from index_table import vocabulary
from labels import apply
from leakage import tokens
from measurement import measured, profile
from opportunities import inventory, offsets
from overlap import Overlap
from shards import read
from unique_inputs import fingerprint


def combine(profiles):
    totals = {key: Counter() for key in ("fixes", "joint", "shapes")}
    for report in profiles:
        for key, counts in totals.items():
            counts.update(report[key])
    return totals


def audit(part):
    shards, expected = part
    lexicon = set(vocabulary())
    blocked = Overlap(PANEL)
    originals = []
    identities = bytearray()
    totals = Counter()
    reports = []
    with WINDOWS.open("rb") as corpus:
        for shard in shards:
            observations = []
            clean_words = heard_words = 0
            for row in read(shard):
                offset = row["offset"]
                originals.append(offset)
                identities.extend(fingerprint(row))
                corpus.seek(offset)
                source = json.loads(corpus.readline())
                clean = source["text"]
                seq = tokens(clean)
                blocked.check(seq)
                blocked.check(tokens(row["text"]))
                if ("\n" in row["text"] or apply(row, lexicon) != clean
                        or apply(row, lexicon, paragraph=True) != clean):
                    raise ValueError(f"Replay failed at {offset}")
                obs = measured(row, lexicon)
                observations.append(obs)
                clean_words += len(seq)
                heard_words += len(row["casing"])
                if source["source"] == "libriheavy":
                    totals["book_words"] += len(seq)
            reports.append(profile(observations))
            shard.update(words=clean_words, heard_words=heard_words)
            totals.update(words=clean_words, heard_words=heard_words)
    actual = combine(reports)
    totals["clean"] = actual["joint"].pop("0:0", 0)
    if actual != expected:
        raise ValueError("Serialized labels disagree with allocated budgets")
    totals["round_trips"] = len(originals)
    return shards, actual, totals, np.asarray(originals, dtype=np.int64), identities


def summarize(parts):
    seen = np.sort(np.concatenate([p[3] for p in parts]))
    if not np.array_equal(seen, offsets(inventory())):
        raise ValueError("Training needs exactly one base row per corpus window")
    totals = Counter()
    identities = np.frombuffer(b"".join(p[4] for p in parts), dtype="V32")
    if len(np.unique(identities)) != len(identities):
        raise ValueError("Duplicate inline training input")
    for _, _, counts, _, _ in parts:
        totals.update(counts)
    if (abs(totals["clean"] / totals["round_trips"] - CONFIG["clean_fraction"]) > 0.005
            or totals["book_words"] * 100 > totals["words"] * 15):
        raise ValueError("Unexpected clean fraction or book share")
    report = combine(p[1] for p in parts)
    report.update(totals, base_windows=len(seen), base_words=totals["words"], duplicate_inputs=0,
                  document_matches=0, shared_grams=0)
    return report, dict(base=[s for p in parts for s in p[0]])
