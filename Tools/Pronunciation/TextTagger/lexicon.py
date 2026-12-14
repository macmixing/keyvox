"""Pinned CMUdict spellings, preserving stress and alternate readings."""
from collections import defaultdict
import re

from inputs import excluded, key

SPELLING = re.compile("'?[a-z]+(?:'[a-z]+)*'?")


def dictionary(lines):
    entries = defaultdict(set)
    for line in lines:
        fields = line.partition("#")[0].split()
        if not fields:
            continue
        word = re.sub(r"\(\d+\)$", "", key(fields[0]))
        if SPELLING.fullmatch(word) and not excluded(word):
            if len(fields) == 1:
                raise ValueError("Missing pronunciation")
            entries[word].add(tuple(fields[1:]))
    return entries
