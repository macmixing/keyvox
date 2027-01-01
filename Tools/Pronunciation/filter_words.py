"""Take the words of the typing models' pinned English exclusions, and the words built on them, out
of the pronunciation data.

KeyVox still has to know them as words, or it would take them for a misheard dictionary entry. So
the ones with a pronunciation are kept as hashes, which tell nothing to a reader."""

import json
import re
import sqlite3
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "KeyVoxTypingModels"))
from offensive_words import letter_form, patterns
from sources import PROFANITY_LIST

from built_words import BuiltWords

LEXICON = "lexicon-v1.tsv"
COMMON_WORDS = "common-words-v1.txt"
HASHED_WORDS = "hashed-words-v1.txt"
# The severity the exclusion list gives its worst terms.
SEVEREST = 4


def word_hash(word: str) -> str:
    """64-bit FNV-1a, as `WordHash` computes it."""
    value = 0xCBF29CE484222325
    for byte in word.encode():
        value = (value ^ byte) * 0x100000001B3 % 2**64
    return f"{value:016x}"


def severest_term(exclusions: Path, directory: Path) -> re.Pattern:
    entries = json.loads(exclusions.read_text(encoding="utf-8"))
    severest = directory / "severest.json"
    severest.write_text(json.dumps([entry for entry in entries if entry["severity"] == SEVEREST]))
    return re.compile("|".join(patterns(severest)))


def words_noted_offensive(scowl: Path) -> set[str]:
    """The words SCOWL itself notes as offensive."""
    with sqlite3.connect(scowl) as database:
        rows = database.execute("SELECT DISTINCT word FROM scowl_v0 WHERE usage_note LIKE 'offensive%'")
        return {letter_form(word) for word, in rows}


def filter_words(directory: Path, spellings: Path, scowl: Path) -> dict:
    source, = PROFANITY_LIST.files
    exclusions = directory / "en.json"
    subprocess.run(["curl", "-fsSL", source.url, "-o", exclusions], check=True)
    term = re.compile("|".join(patterns(exclusions)))
    built_words = BuiltWords(
        is_term=lambda word: term.fullmatch(word) is not None,
        severest_term=severest_term(exclusions, directory),
        spellings=spellings.read_text(encoding="utf-8").split("\n"),
    )
    noted = words_noted_offensive(scowl)

    def is_excluded(row: str) -> bool:
        word = letter_form(row.partition("\t")[0])
        return term.fullmatch(word) is not None or word in noted or built_words.contains(word)

    removed_rows = {}
    for name in (LEXICON, COMMON_WORDS):
        path = directory / name
        rows = path.read_text(encoding="utf-8").splitlines(keepends=True)
        removed = {row for row in rows if is_excluded(row)}
        path.write_text("".join(row for row in rows if row not in removed), encoding="utf-8")
        removed_rows[name] = len(removed)
        if name == LEXICON:
            hashes = sorted(word_hash(row.partition("\t")[0]) for row in removed)
            (directory / HASHED_WORDS).write_text("".join(f"{value}\n" for value in hashes), encoding="utf-8")
    return {"source": source.url, "removed_rows": removed_rows}


if __name__ == "__main__":
    print(json.dumps(filter_words(*map(Path, sys.argv[1:]))))
