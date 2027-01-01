"""Finds the words built on the terms an exclusion list names, which the list itself leaves out."""

import re
from collections.abc import Callable

from offensive_words import letter_form

ENDINGS = (
    "ed ing ings er ers ery eries y ier iest ily iness ish ishly ishness ness like ism isms dom doms "
    "hood ly ie ies let lets ling lings ess esses able ize ized izing izes ization"
).split()
VOWELS = "aeiou"


def bases(word: str) -> set[str]:
    """What `word` may be without one of the endings, undoing what English does to a word before it."""
    found = set()
    for ending in ENDINGS:
        stem = word.removesuffix(ending)
        if stem == word or len(stem) < 2:
            continue
        found.add(stem)
        if ending[0] in VOWELS + "y":
            found.add(stem + "e")
            if stem[-1] == stem[-2] and stem[-1] not in VOWELS:
                found.add(stem[:-1])
        if ending.startswith("i"):
            found.add(stem + "y")
        if stem.endswith("i"):
            found.add(stem[:-1] + "y")
    return found


class BuiltWords:
    """`spellings` are the words of a dictionary as it writes them. They tell a word that only looks
    built on a term, since it is built on another word too, and a name, which has a capital."""

    def __init__(self, is_term: Callable[[str], bool], severest_term: re.Pattern, spellings: list[str]):
        self.is_term = is_term
        self.severest_term = severest_term
        self.known = {letter_form(spelling) for spelling in spellings}
        self.ordinary = self.known - {letter_form(spelling) for spelling in spellings if spelling != spelling.lower()}

    def contains(self, word: str) -> bool:
        return word in self.ordinary and self._has_only_terms_behind(word) or self._joins_severest_term(word)

    def _has_only_terms_behind(self, word: str) -> bool:
        return self._is_built_on_term(word) and not self._is_built_on_other_word(word)

    def _is_built_on_term(self, word: str) -> bool:
        return any(self.is_term(base) or self._is_built_on_term(base) for base in bases(word) if len(base) < len(word))

    def _is_built_on_other_word(self, word: str) -> bool:
        return any(
            base in self.known and not self.is_term(base) and not self._has_only_terms_behind(base)
            for base in bases(word) if base != word
        )

    def _joins_severest_term(self, word: str) -> bool:
        match = self.severest_term.match(word)
        return match is not None and len(word) - match.end() > 2 and word[match.end():] in self.known
