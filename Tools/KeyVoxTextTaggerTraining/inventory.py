"""Recheck the complete pool and index window byte offsets by length."""
from collections import Counter, defaultdict
import hashlib
import json

from dataset import DATA, LOCAL, PANEL, WINDOWS, check_inputs, digest, save
from index_table import vocabulary
from inputs import key
from overlap import Overlap
from phrases import spans


def main():
    check_inputs()
    lexicon = set(vocabulary())
    blocked = Overlap(PANEL)
    sources, words = Counter(), Counter()
    offsets = defaultdict(list)
    seen = set()
    previous, tail = None, ()
    with WINDOWS.open("rb") as rows:
        offset = 0
        for line in rows:
            row = json.loads(line)
            text, source = row["text"], row["source"]
            parts = list(spans(text, lexicon))
            # Phase 1 ignores dictionary edge apostrophes.
            seq = tuple(key(w.strip("'")) for _, _, w in parts)
            fingerprint = hashlib.sha256(" ".join(seq).encode()).digest()
            if fingerprint in seen:
                raise ValueError(f"Duplicate at {offset}")
            seen.add(fingerprint)
            document = source, row["id"]
            joined = tail + seq if document == previous else seq
            blocked.check(joined)
            tail, previous = joined[-7:], document
            offsets[len(seq)].append(offset)
            sources[source] += 1
            words[source] += len(seq)
            offset += len(line)
            if len(seen) % 250000 == 0:
                print(len(seen), flush=True)
    path = LOCAL / "inventory.json"
    save(path, dict(offsets=offsets))
    save(DATA / "inventory.json", dict(windows=sources, words=words, references=blocked.count,
                                      inventory_sha256=digest(path),
                                      duplicates=0, document_matches=0, shared_grams=0))


if __name__ == "__main__":
    main()
