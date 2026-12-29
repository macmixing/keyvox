#!/usr/bin/env python3
"""Writes the words KeyVoxLinguistics reads as signs that a number is a value and not a clock time.

WordNet files every meaning of a noun under one broad kind. Attributes, amounts, natural phenomena, relations, shapes,
and substances have values. Acts, events, times, and groups happen or gather at an hour instead. A noun is a quantity
when it is mostly used for something with a value, or when its definition says that it is counted or measured. A phrase
is listed when its last word alone is not.

Units are the nouns WordNet files below its units of measurement, other than those of time. The setting verbs are those
often used for giving something a value or keeping it as it is.

Usage: write_quantity_words.py <extracted WordNet-3.0 folder> <word exclusions> <output folder>
The folder is the official archive pinned in sources.lock.json, unpacked. The exclusions are the English list pinned in
Tools/KeyVoxTypingModels.
"""

import pathlib
import re
import sys

from write_money_words import read, words

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[2] / "KeyVoxTypingModels"))
from offensive_words import letter_form, patterns

# The numbers of WordNet's files.
ACTS, ARTIFACTS, ATTRIBUTES, COGNITION, COMMUNICATION, EVENTS = 4, 6, 7, 9, 10, 11
GROUPS, PHENOMENA, AMOUNTS, RELATIONS, SHAPES, SUBSTANCES, TIMES = 14, 19, 23, 24, 25, 27, 28

HAPPENINGS = {ACTS, EVENTS, GROUPS, TIMES}
VALUED = {ATTRIBUTES, PHENOMENA, AMOUNTS, RELATIONS, SHAPES, SUBSTANCES}

# Everything WordNet files below these is said in numbers. The first sense of the word in the file is meant.
QUANTITIES = [
    ("magnitude", ATTRIBUTES), ("magnitude_relation", RELATIONS), ("fundamental_quantity", AMOUNTS),
    ("numerical_quantity", COGNITION), ("statistic", COGNITION), ("concentration", ATTRIBUTES), ("spacing", ATTRIBUTES),
]
# These are numbers, units, and containers themselves, not what has a value.
COUNTS = [
    ("unit_of_measurement", AMOUNTS), ("indefinite_quantity", AMOUNTS), ("integer", AMOUNTS), ("containerful", AMOUNTS),
    ("container", ARTIFACTS),
]
PERIODS = [("time_period", TIMES), ("time_unit", TIMES), ("point", TIMES)]
UNITS = [("unit_of_measurement", AMOUNTS)]
CURRENCIES = [("monetary_unit", AMOUNTS)]

DOSED = words("measured (?:portion|amount|quantity)|^the quantity of")
MEASURED = words(
    "numbers?|numerical|ratio|rate|magnitude|measured?|measures|measurement|computed|amount|quantity|distance|length"
    "|proportion|average|value|difference in electrical|flow of electricity|scale"
)
MEASURING = words("measurement|amount|quantity|numbers")
MEASURED_FILES = {ATTRIBUTES, COGNITION, COMMUNICATION, PHENOMENA, AMOUNTS, RELATIONS, SHAPES}
SETTING = words(
    "(?:put into|keep in|remain in) a certain|unchanged|fix definitely|fix conclusively|fix or determine the value|value of"
    "|assign a rank|estimate of|restrict the number"
)

# The least share of a word's uses that are measured, that have any value, that are a unit, and that set something.
MEASURED_SHARE = 0.2
VALUED_SHARE = 0.5
UNIT_SHARE = 0.5
SETTING_SHARE = 0.2
# Something with a value that is not measured counts only when few of its uses happen at an hour.
MOST_HAPPENINGS = 0.3


def main(folder, exclusions, output):
    senses, entries, uses = read(folder / "dict")
    verb_forms = {line.split()[0] for line in (folder / "dict" / "verb.exc").open(encoding="latin-1")}
    above = {}

    def roots(names):
        return {next(sense for sense in entries[word, "n"] if senses[sense].file == file) for word, file in names}

    def is_below(sense, found):
        if sense not in above:
            above[sense] = {sense}.union(*(is_above(parent) for parent in senses[sense].above))
        return bool(above[sense] & found)

    def is_above(sense):
        is_below(sense, set())
        return above[sense]

    quantities, counts, periods, units, currencies = map(roots, (QUANTITIES, COUNTS, PERIODS, UNITS, CURRENCIES))

    def is_measured(sense):
        # What a definition adds after its first part only explains more.
        file, definition = senses[sense].file, senses[sense].definition.split(";")[0]
        if DOSED.search(definition):
            return True
        if is_below(sense, periods) or is_below(sense, counts):
            return False
        said = {ACTS: MEASURING, **dict.fromkeys(MEASURED_FILES, MEASURED)}.get(file)
        return is_below(sense, quantities) or bool(said and said.search(definition))

    def is_valued(sense):
        return is_measured(sense) or senses[sense].file in VALUED and not is_below(sense, counts)

    def happens(sense):
        return senses[sense].file in HAPPENINGS and not is_measured(sense)

    def share(word, holds, pos="n"):
        """How much of the word's use the test holds for. Every sense counts once more than it occurs in WordNet's texts."""
        every = entries[word, pos]
        return sum(uses[word, sense] + 1 for sense in every if holds(sense)) / sum(uses[word, sense] + 1 for sense in every)

    def is_quantity(word):
        first = entries[word, "n"][0]
        valued, happening = share(word, is_valued), share(word, happens)
        if happening >= valued:
            return False
        if is_measured(first) or share(word, is_measured) >= MEASURED_SHARE:
            return True
        is_used = "_" in word or any(uses[word, sense] for sense in entries[word, "n"])
        return valued >= VALUED_SHARE and happening <= MOST_HAPPENINGS * valued and (is_used or senses[first].file == PHENOMENA)

    def is_unit(word):
        return len(word) > 1 and word not in verb_forms and (word, "r") not in entries and share(
            word, lambda sense: is_below(sense, units) and not is_below(sense, periods) and not is_below(sense, currencies)
        ) >= UNIT_SHARE

    excluded = re.compile("|".join(patterns(exclusions)))

    def listable(pos):
        return [word for word, found in entries if found == pos and not excluded.fullmatch(letter_form(word.replace("_", " ")))]

    nouns = listable("n")
    single = {word for word in nouns if word.isalpha() and is_quantity(word)}
    phrases = {
        word for word in nouns
        if word.replace("_", "").isalpha() and "_" in word and word.split("_")[-1] not in single and is_quantity(word)
    }
    found = {
        "quantity_nouns.txt": single | phrases,
        "unit_names.txt": {word for word in nouns if word.isalpha() and is_unit(word)},
        "setting_verbs.txt": {
            word for word in listable("v")
            if word.isalpha() and share(word, lambda sense: bool(SETTING.search(senses[sense].definition)), "v") >= SETTING_SHARE
        },
    }
    for name, listed in found.items():
        (output / name).write_text("".join(sorted(word.replace("_", " ") + "\n" for word in listed)), encoding="utf-8")


if __name__ == "__main__":
    main(*map(pathlib.Path, sys.argv[1:]))
