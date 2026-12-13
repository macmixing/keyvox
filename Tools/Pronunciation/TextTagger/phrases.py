"""Extract cased, contiguous word runs for phrase counting."""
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
