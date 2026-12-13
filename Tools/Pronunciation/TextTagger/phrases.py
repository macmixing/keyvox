"""Count only cased, contiguous sequences whose prefixes pass the floor."""
from collections import Counter
import json
import re
import sys

from inputs import WORD, key

FLOOR = 2


# Leave paired quotes outside the span, including around a dictionary contraction.
QUOTED = re.compile(r"(?<!\w)['‘](?=\w).*?(?<=\w)['’](?!\w)")


def spans(text, lexicon):
    quotes = {i for pair in QUOTED.finditer(text) for i in (pair.start(), pair.end() - 1)}
    text = text.replace("’", "'")
    for match in WORD.finditer(text):
        start, end = match.span()
        if (start and text[start - 1] == "'" and start - 1 not in quotes
                and key(text[start - 1:end]) in lexicon):
            start -= 1
        if (text[end:end + 1] == "'" and end not in quotes
                and key(text[start:end + 1]) in lexicon):
            end += 1
        yield start, end, text[start:end]


def runs(text, lexicon):
    run = []
    end = 0
    for start, stop, word in spans(text, lexicon):
        allowed = word in lexicon or key(word) in lexicon
        if run and (not allowed or not text[end:start].isspace()):
            yield tuple(run)
            run.clear()
        if allowed:
            run.append(sys.intern(word))
        end = stop
    if run:
        yield tuple(run)


def frequent(sequences, floor=FLOOR, phrase_floor=None):
    counts = Counter((word,) for seq in sequences for word in seq)
    width = 1
    while counts:
        minimum = phrase_floor if phrase_floor and width > 2 else floor
        level = {span: n for span, n in counts.items() if n >= minimum}
        if not level:
            return
        yield from level.items()
        # A sequence cannot occur more often than either overlapping subspan.
        counts = Counter()
        survivors = []
        for seq in sequences:
            keep = False
            for start in range(len(seq) - width):
                if (seq[start:start + width] in level and
                        seq[start + 1:start + width + 1] in level):
                    counts[seq[start:start + width + 1]] += 1
                    keep = True
            if keep:
                survivors.append(seq)
        sequences = survivors
        width += 1


def inventory(path, lexicon):
    with path.open() as windows:
        sequences = [seq for line in windows for seq in runs(json.loads(line)["text"], lexicon)]
    return {" ".join(span): n for span, n in frequent(sequences, phrase_floor=4)}
