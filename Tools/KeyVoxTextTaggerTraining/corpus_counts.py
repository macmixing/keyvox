"""Learn frequency, capitalization and clause tendencies solely from clean windows."""
from collections import Counter
from concurrent.futures import ProcessPoolExecutor
import json

import numpy as np

from dataset import LOCAL, WINDOWS, check_inputs, digest, save
from inputs import WORD, key
from labels import GAP, TERMINALS
from dataset import DATA

COUNTS = LOCAL / "context-counts.json"


def scan(chunk):
    counts = [Counter() for _ in range(6)]
    with WINDOWS.open("rb") as source:
        source.seek(int(chunk[0]))
        for _ in chunk:
            text = json.loads(source.readline())["text"]
            prev, end = None, 0
            for match in WORD.finditer(text):
                word = match.group()
                norm = key(word)
                gap = text[end:match.start()].strip()
                counts[0][norm] += 1
                if prev and gap not in TERMINALS:
                    counts[1][norm] += 1
                    if word[0].isupper():
                        counts[2][norm] += 1
                    if gap == GAP["replace_with_comma"].strip():
                        counts[3][norm] += 1
                        counts[4][prev] += 1
                else:
                    counts[5][norm] += 1
                prev, end = norm, match.end()
    return counts


def load():
    return json.loads(COUNTS.read_text())


if __name__ == "__main__":
    check_inputs()
    source = LOCAL/"inventory.json"
    if digest(source) != json.loads((DATA/"inventory.json").read_text())["inventory_sha256"]:
        raise ValueError("Unverified inventory")
    offsets = json.loads(source.read_text())["offsets"]
    starts = np.sort(np.fromiter((n for seq in offsets.values() for n in seq), dtype=np.int64))
    merged = [Counter() for _ in range(6)]
    with ProcessPoolExecutor(6) as pool:
        for counts in pool.map(scan, np.array_split(starts, 6)):
            for total, part in zip(merged, counts):
                total.update(part)
    save(COUNTS, {w: [c[w] for c in merged] for w, n in merged[0].items() if n >= 2})
    print(len(merged[0]), digest(COUNTS))
