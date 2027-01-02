"""Take slurs out of the pronunciation data: the terms of the typing models' pinned English
exclusions, the words built on them, the words SCOWL notes as offensive, and those of
`added_exclusions.txt`, which no list names.

KeyVox still has to know them as words, or it would take them for a misheard dictionary entry. So
the ones with a pronunciation are kept in a form only the word itself opens."""

import json
import re
import sqlite3
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "KeyVoxTypingModels"))
from offensive_words import is_left_out, letter_form, patterns
from sources import PROFANITY_LIST

from built_words import BuiltWords

LEXICON = "lexicon-v1.tsv"
COMMON_WORDS = "common-words-v1.txt"
# These lists only tell words from names, so the harmless words lost by looking for a term inside
# them are no loss.
SEARCHED_INSIDE = ("other-words-v1.txt", "known-words-v1.txt")
HASHED_WORDS = "hashed-words-v1.tsv"
# The name the exclusion list is downloaded to.
EXCLUSIONS = "en.json"
# Hashes too. Words in other uses of a term that its exclusion entry excepts can be added here.
ADDED_EXCLUSIONS = Path(__file__).with_name("added_exclusions.txt")
# Stands for the term in the exceptions of an exclusion entry.
TERM = "*"


def hash_value(data: bytes) -> int:
    """64-bit FNV-1a, as `WordHash` computes it."""
    value = 0xCBF29CE484222325
    for byte in data:
        value = (value ^ byte) * 0x100000001B3 % 2**64
    return value


def word_hash(word: str) -> str:
    return f"{hash_value(word.encode()):016x}"


def hashed_row(word: str, pronunciation: str) -> str:
    """As `HashedWordList` reads it."""
    hidden = bytes(byte ^ hash_value(word.encode() + bytes([index])) >> 32 & 0xFF
                   for index, byte in enumerate(pronunciation.encode()))
    return f"{word_hash(word)}\t{hidden.hex()}\n"


def hashes(path: Path) -> frozenset[str]:
    """The words of a hashed list, as `word_hash` writes them."""
    return frozenset(row.split("\t")[0] for row in path.read_text(encoding="utf-8").splitlines())


def exclusion_matcher(directory: Path) -> re.Pattern:
    """One expression that matches the letter form of every excluded term."""
    source, = PROFANITY_LIST.files
    exclusions = directory / EXCLUSIONS
    subprocess.run(["curl", "-fsSL", source.url, "-o", exclusions], check=True)
    return re.compile("|".join(patterns(exclusions)))


def excepted_words(exclusions: Path) -> set[str]:
    """The harmless words the exclusion list names beside its terms."""
    return {
        letter_form(exception.replace(TERM, term))
        for entry in json.loads(exclusions.read_text(encoding="utf-8")) if is_left_out(entry)
        for exception in entry.get("exceptions", []) for term in entry["match"].split("|")
    }


def words_noted_offensive(scowl: Path) -> set[str]:
    """The words SCOWL itself notes as offensive."""
    with sqlite3.connect(scowl) as database:
        rows = database.execute("SELECT DISTINCT word FROM scowl_v0 WHERE usage_note LIKE 'offensive%'")
        return {letter_form(word) for word, in rows}


def filter_words(directory: Path, spellings: Path, scowl: Path) -> dict:
    source, = PROFANITY_LIST.files
    term = exclusion_matcher(directory)
    built_words = BuiltWords(
        is_term=lambda word: term.fullmatch(word) is not None,
        spellings=spellings.read_text(encoding="utf-8").split("\n"),
    )
    excepted = excepted_words(directory / EXCLUSIONS)
    noted = words_noted_offensive(scowl)
    added = set(ADDED_EXCLUSIONS.read_text(encoding="utf-8").split())

    def is_excluded(row: str, searches_inside: bool) -> bool:
        word = letter_form(row.split("\t")[0])
        if searches_inside and term.search(word):
            return True
        if term.fullmatch(word) or word in noted or word_hash(word) in added:
            return True
        return word not in excepted and built_words.contains(word)

    removed_rows = {}
    for name in (LEXICON, COMMON_WORDS, *SEARCHED_INSIDE):
        path = directory / name
        rows = path.read_text(encoding="utf-8").splitlines(keepends=True)
        removed = {row for row in rows if is_excluded(row, name in SEARCHED_INSIDE)}
        path.write_text("".join(row for row in rows if row not in removed), encoding="utf-8")
        removed_rows[name] = len(removed)
        if name == LEXICON:
            hashed = sorted(hashed_row(*row.rstrip("\n").split("\t")) for row in removed)
            (directory / HASHED_WORDS).write_text("".join(hashed), encoding="utf-8")
    return {"source": source.url, "removed_rows": removed_rows}


if __name__ == "__main__":
    print(json.dumps(filter_words(*map(Path, sys.argv[1:]))))
