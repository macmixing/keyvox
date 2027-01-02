#!/usr/bin/env python3
"""Writes the common first names KeyVoxLinguistics tells from other words that start a sentence.

A name is listed when at least one person in ten thousand has it, among the women or the men of the 1990 census of the
United States.

Usage: write_first_names.py <folder of the two census files> <word exclusions> <output file>
The census files are pinned in sources.lock.json. The exclusions are the English list pinned in
Tools/KeyVoxTypingModels.
"""

import json
import pathlib
import re
import sys

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "KeyVoxTypingModels"))
from offensive_words import letter_form, patterns

# In percent, as the census writes it.
LEAST_SHARE = 0.01


def main(folder, exclusions, output):
    excluded = re.compile("|".join(patterns(exclusions)))
    names = set()
    for file in json.loads((HERE / "sources.lock.json").read_text(encoding="utf-8"))["files"]:
        for line in (folder / file["path"]).read_text(encoding="ascii").splitlines():
            name, share, *_ = line.split()
            if float(share) >= LEAST_SHARE and not excluded.search(letter_form(name)):
                names.add(name.lower())
    output.write_text("".join(name + "\n" for name in sorted(names)), encoding="utf-8")


if __name__ == "__main__":
    main(*map(pathlib.Path, sys.argv[1:]))
