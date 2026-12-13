"""Recheck the complete pool, count heard forms and locate scarce target spans."""
from collections import Counter, defaultdict
import hashlib
import json

from dataset import DATA, LOCAL, PANEL, TABLE, WINDOWS, check_inputs, digest, save
from candidates import Index, invert, load
from inputs import key
from overlap import Overlap
from phrases import spans


def main():
    check_inputs()
    table, lexicon = load()
    inverse = invert(table)
    pairs = Counter((h.count(" ") + 1, t.count(" ") + 1) for t, hs in inverse.items() for h in hs)
    rare = defaultdict(set)
    for target, heard in inverse.items():
        for h in heard:
            pair = h.count(" ") + 1, target.count(" ") + 1
            if pairs[pair] < 2500:
                rare[target].add("%d:%d" % pair)
    index = Index(table.keys() | rare.keys())
    del inverse
    blocked = Overlap(PANEL)
    counts, sources, words = Counter(), Counter(), Counter()
    offsets = defaultdict(list)
    locations = defaultdict(list)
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
            found = set()
            for i, j, phrase in index.matches(text, parts):
                if phrase in table:
                    counts[phrase] += 1
                if phrase in rare and text[parts[i][0]:parts[j-1][1]] == phrase:
                    found.update(rare[phrase])
            for pair in found:
                locations[pair].append(offset)
            offset += len(line)
            if len(seen) % 250000 == 0:
                print(len(seen), flush=True)
    if counts.keys() != table.keys():
        raise ValueError(f"Missing {len(table.keys() - counts.keys())} heard forms")
    path = LOCAL / "inventory.json"
    save(path, dict(counts=counts, offsets=offsets, locations=locations))
    save(DATA / "inventory.json", dict(windows=sources, words=words, references=blocked.count,
                                      table_sha256=digest(TABLE), inventory_sha256=digest(path),
                                      duplicates=0, document_matches=0, shared_grams=0))


if __name__ == "__main__":
    main()
