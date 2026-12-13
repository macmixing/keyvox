"""Look up complete, case-sensitive Phase 2 spans without crossing punctuation."""
from collections import defaultdict

from dataset import TABLE, WORK
from artifacts import check_build
from inputs import key
from table import read


def load():
    check_build()
    lexicon = set()
    for name in ("lexicon.tsv", "supplement.tsv"):
        with (WORK / name).open() as lines:
            lexicon.update(line.partition("\t")[0] for line in lines)
    return read(TABLE), lexicon


class Index:
    def __init__(self, sequences):
        self.prefixes = set()
        self.sequences = sequences
        for phrase in sequences:
            while " " in phrase:
                phrase = phrase.rpartition(" ")[0]
                self.prefixes.add(phrase)

    def matches(self, text, spans):
        for i, (_, _, phrase) in enumerate(spans):
            j = i + 1
            while True:
                if phrase in self.sequences:
                    yield i, j, phrase
                if (phrase not in self.prefixes or j == len(spans)
                        or text[spans[j-1][1]:spans[j][0]] != " "):
                    break
                phrase += " " + spans[j][2]
                j += 1


def invert(table):
    result = defaultdict(list)
    for heard, targets in table.items():
        for target in targets:
            if key(heard) != key(target):
                result[target].append(heard)
    return result
