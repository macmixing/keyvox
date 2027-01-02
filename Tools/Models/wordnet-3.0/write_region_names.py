#!/usr/bin/env python3
"""Writes the names of countries, states, provinces, counties, and islands, which KeyVoxLinguistics reads behind the
name of a place to tell what place is meant.

A name is listed as WordNet writes it, for each of the places WordNet files below these kinds. The last word of a kind
of place has no capital.

Usage: write_region_names.py <extracted WordNet-3.0 folder> <word exclusions> <output file>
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
OBJECTS, LOCATIONS = 17, 15
# The first sense of the word in the file is meant.
REGIONS = [("country", LOCATIONS), ("state", LOCATIONS), ("county", LOCATIONS), ("island", OBJECTS)]


def main(folder, exclusions, output):
    senses, entries, _ = read(folder / "dict")
    roots = {next(sense for sense in entries[word, "n"] if senses[sense].file == file) for word, file in REGIONS}

    def is_below_root(sense):
        found, waiting = {sense}, [sense]
        while waiting:
            above = set(senses[waiting.pop()].above) - found
            found |= above
            waiting += above
        return bool(found & roots)

    excluded = re.compile("|".join(patterns(exclusions)))
    names = {
        written.replace("_", " ").removesuffix(".")
        for sense, details in senses.items() if sense not in roots and is_below_root(sense)
        for written in details.written if written.split("_")[-1][0].isupper()
    }
    names = {name for name in names if not any(excluded.search(letter_form(word)) for word in name.split())}
    output.write_text("".join(name + "\n" for name in sorted(names)), encoding="utf-8")


if __name__ == "__main__":
    main(*map(pathlib.Path, sys.argv[1:]))
