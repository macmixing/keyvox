"""Split text into cased words, keeping dictionary edge apostrophes attached."""
import re

from inputs import WORD, key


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
