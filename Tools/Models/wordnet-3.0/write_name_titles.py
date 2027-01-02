#!/usr/bin/env python3
"""Writes the words KeyVoxLinguistics reads as standing before a person's name without being a part of it.

These are the forms of address, the relatives, the people WordNet files below those who lead, rule, teach, heal,
judge, or serve in a rank, and the days of the week, since a name often follows one of them. A word is listed when that
is mostly what it is used for, and a form of address itself whatever else it means. A meaning that WordNet writes with a
capital is somebody's own name, or a people's, and one its texts never use is hardly ever said, so neither counts for
people. Common first names are left out, and the titles of aristocrats get a list of their own, since most people called
by one of those have it as their name.

Usage: write_name_titles.py <extracted WordNet-3.0 folder> <word exclusions> <first names> <titles> <aristocrats>
The last two are the files it writes.
The folder is the official archive pinned in sources.lock.json, unpacked. The exclusions are the English list pinned in
Tools/KeyVoxTypingModels. The first names are the list Tools/FirstNames writes.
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
    ("day_of_the_week", TIMES),
]
# WordNet files them with the leaders.
ARISTOCRAT = ("aristocrat", PEOPLE)
# How the definition of a form of address starts where WordNet files it with the people who have it.
TITLE_DEFINITION = re.compile(r"(?:a )?title used")
# The least share of a word's uses that stand before names.
TITLE_SHARE = 0.5


def main(folder, exclusions, first_names, titles_output, aristocrats_output):
    senses, entries, uses = read(folder / "dict")

    def root(word, file):
        return next(sense for sense in entries[word, "n"] if senses[sense].file == file)

    roots = {root(*title) for title in TITLES}
    aristocrat = root(*ARISTOCRAT)
    title_of_respect = root(*TITLE_OF_RESPECT)

    def is_aristocrat(sense):
        return aristocrat in with_kinds(sense)

    def is_below_root(sense):
        return bool(with_kinds(sense) & roots) and not is_aristocrat(sense)

    def with_kinds(sense):
        found, waiting = {sense}, [sense]
        while waiting:
            above = set(senses[waiting.pop()].above) - found
            found |= above
            waiting += above
        return found

    def is_title(word, sense, is_kind):
        """An abbreviation has a capital anyway, and WordNet's texts hold none."""
        if not is_kind(sense) or senses[sense].file != PEOPLE or word.endswith("."):
            return is_kind(sense)
        is_name = any(written[0].isupper() and written.lower() == word for written in senses[sense].written)
        return not is_name and any(uses[other, sense] for other in senses[sense].words)

    def is_mostly(word, is_kind):
        every = entries[word, "n"]
        titles = sum(uses[word, sense] + 1 for sense in every if is_title(word, sense, is_kind))
        return titles >= TITLE_SHARE * sum(uses[word, sense] + 1 for sense in every)

    def is_form_of_address(word):
        return any(
            title_of_respect in senses[sense].above or TITLE_DEFINITION.match(senses[sense].definition)
            for sense in entries[word, "n"]
        )

    # What only contains an excluded term goes too, since the source list names terms and not the words built on them.
    excluded = re.compile("|".join(patterns(exclusions)))
    words = {
        word for word, pos in entries
        if pos == "n" and word.removesuffix(".").isalpha() and not excluded.search(letter_form(word))
    }
    aristocrats = {word for word in words if is_mostly(word, is_aristocrat)}
    titles = {word.removesuffix(".") for word in words if is_form_of_address(word) or is_mostly(word, is_below_root)}
    titles -= set(first_names.read_text(encoding="utf-8").split())
    for listed, output in [(titles, titles_output), (aristocrats, aristocrats_output)]:
        output.write_text("".join(sorted(word + "\n" for word in listed)), encoding="utf-8")


if __name__ == "__main__":
    main(*map(pathlib.Path, sys.argv[1:]))
