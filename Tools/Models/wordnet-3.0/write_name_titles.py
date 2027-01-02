#!/usr/bin/env python3
"""Writes the words KeyVoxLinguistics reads as standing before a person's name without being a part of it.

These are the forms of address, the relatives, the people WordNet files below those who lead, rule, teach, heal,
judge, or serve in a rank, and the days of the week, since a name often follows one of them. A word is listed when that
is mostly what it is used for, and a form of address itself whatever else it means. A meaning that WordNet writes with a
capital is somebody's own name, or a people's, and one its texts never use is hardly ever said, so neither counts for
people.

Usage: write_name_titles.py <extracted WordNet-3.0 folder> <word exclusions> <output file>
The folder is the official archive pinned in sources.lock.json, unpacked. The exclusions are the English list pinned in
Tools/KeyVoxTypingModels.
"""

import pathlib
import re
import sys

from write_money_words import read

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[2] / "KeyVoxTypingModels"))
from offensive_words import letter_form, patterns

# The numbers of WordNet's files.
COMMUNICATION, PEOPLE, TIMES = 10, 18, 28

TITLE_OF_RESPECT = ("title_of_respect", COMMUNICATION)
# Everything WordNet files below these stands before names. The first sense of the word in the file is meant.
TITLES = [
    TITLE_OF_RESPECT, ("relative", PEOPLE), ("leader", PEOPLE), ("ruler", PEOPLE), ("educator", PEOPLE),
    ("health_professional", PEOPLE), ("official", PEOPLE), ("military_officer", PEOPLE), ("lawman", PEOPLE),
    ("aristocrat", PEOPLE), ("day_of_the_week", TIMES),
]
# How the definition of a form of address starts where WordNet files it with the people who have it.
TITLE_DEFINITION = re.compile(r"(?:a )?title used")
# The least share of a word's uses that stand before names.
TITLE_SHARE = 0.5


def main(folder, exclusions, output):
    senses, entries, uses = read(folder / "dict")

    def root(word, file):
        return next(sense for sense in entries[word, "n"] if senses[sense].file == file)

    roots = {root(*title) for title in TITLES}
    title_of_respect = root(*TITLE_OF_RESPECT)

    def is_below_root(sense):
        found, waiting = {sense}, [sense]
        while waiting:
            above = set(senses[waiting.pop()].above) - found
            found |= above
            waiting += above
        return bool(found & roots)

    def is_title(word, sense):
        """An abbreviation has a capital anyway, and WordNet's texts hold none."""
        if not is_below_root(sense) or senses[sense].file != PEOPLE or word.endswith("."):
            return is_below_root(sense)
        is_name = any(written[0].isupper() and written.lower() == word for written in senses[sense].written)
        return not is_name and any(uses[other, sense] for other in senses[sense].words)

    def is_listed(word):
        every = entries[word, "n"]
        if any(
            title_of_respect in senses[sense].above or TITLE_DEFINITION.match(senses[sense].definition) for sense in every
        ):
            return True
        titles = sum(uses[word, sense] + 1 for sense in every if is_title(word, sense))
        return titles >= TITLE_SHARE * sum(uses[word, sense] + 1 for sense in every)

    # What only contains an excluded term goes too, since the source list names terms and not the words built on them.
    excluded = re.compile("|".join(patterns(exclusions)))
    listed = {
        word.removesuffix(".") for word, pos in entries
        if pos == "n" and word.removesuffix(".").isalpha() and is_listed(word) and not excluded.search(letter_form(word))
    }
    output.write_text("".join(sorted(word + "\n" for word in listed)), encoding="utf-8")


if __name__ == "__main__":
    main(*map(pathlib.Path, sys.argv[1:]))
