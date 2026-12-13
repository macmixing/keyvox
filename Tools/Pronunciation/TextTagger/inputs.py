"""Use the evaluation tokenizer and typing-model filters for every English input."""
from functools import cache
import re
import sys

from pins import ROOT, SOURCES

sys.path.extend(str(ROOT / "Tools" / d) for d in ("KeyVoxTypingModels", "KeyVoxEvalRunner/panel"))
import hatecheck_slurs
import offensive_words
from alignment import WORD, key, words


@cache
def exclusions():
    patterns = offensive_words.patterns(SOURCES / "profanity-list")
    by_group = hatecheck_slurs.slurs(SOURCES / "hatecheck")
    terms = set().union(*by_group.values())
    if not terms or not patterns:
        raise ValueError("Empty English exclusion source")
    return re.compile("|".join(patterns + offensive_words.hatecheck_patterns(terms)))


@cache
def excluded(word):
    return bool(exclusions().fullmatch(offensive_words.letter_form(word)))
