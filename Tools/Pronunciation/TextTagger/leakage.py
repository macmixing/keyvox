"""Exclude exact references and shared windows, independently of MinHash recall."""
from collections import defaultdict
import hashlib
import json

import evaluation
from pins import ROOT
from inputs import key, words


def tokens(text):
    return tuple(map(key, words(text)))


def references(panel):
    for split in ("dev", "test"):
        yield from evaluation.references(panel, split).values()
    tests = ROOT / "Packages/KeyVoxPredictiveKeyboard/Tests/KeyVoxPredictiveKeyboardTests"
    with (tests / "Fixtures/typing_regression/en/cases.jsonl").open() as rows:
        for line in rows:
            yield " ".join(json.loads(line)["intended"])


def shingles(seq, n):
    for start in range(len(seq) - n + 1):
        yield seq[start:start + n]


def fingerprint(gram):
    return hashlib.blake2b(" ".join(gram).encode(), digest_size=8).digest()


class ReferenceIndex:
    def __init__(self, texts):
        self.short = defaultdict(set)
        self.grams = set()
        self.minima = set()
        for text in texts:
            seq = tokens(text)
            if len(seq) < 8:
                self.short[len(seq)].add(seq)
            else:
                hashes = {fingerprint(g) for g in shingles(seq, 8)}
                self.minima.add(min(hashes))
                self.grams.update(hashes)

    def overlaps(self, seq):
        if any(g in blocked for n, blocked in self.short.items() for g in shingles(seq, n)):
            return True
        hashes = {fingerprint(g) for g in shingles(seq, 8)}
        # Equal minimum hashes prove overlap. Also catch any non-minimum match.
        return bool(hashes and (min(hashes) in self.minima or not hashes.isdisjoint(self.grams)))
