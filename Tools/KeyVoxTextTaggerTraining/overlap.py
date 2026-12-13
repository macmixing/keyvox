"""Exhaustive Phase 1 and keyboard reference checks using literal word tuples."""
from collections import defaultdict

from leakage import references, shingles, tokens


class Overlap:
    def __init__(self, panel):
        self.documents = set()
        self.grams = defaultdict(set)
        self.count = 0
        for reference in references(panel):
            seq = tokens(reference)
            self.documents.add(seq)
            self.grams[min(len(seq), 8)].update(shingles(seq, 8) if len(seq) >= 8 else [seq])
            self.count += 1

    def check(self, seq):
        if seq in self.documents:
            raise ValueError("Full evaluation reference")
        for size, grams in self.grams.items():
            if not grams.isdisjoint(shingles(seq, size)):
                raise ValueError(f"Shared evaluation {size}-gram")
