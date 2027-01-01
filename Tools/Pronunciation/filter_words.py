"""Apply the typing models' pinned English exclusions to pronunciation data."""

import json
import re
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "KeyVoxTypingModels"))
from offensive_words import letter_form, patterns
from sources import PROFANITY_LIST


# The source list names terms, not the words built on them. These lists only tell words from names,
# so the harmless words lost by looking inside them are no loss.
SEARCHED_INSIDE = ("other-words-v1.txt", "known-words-v1.txt")


def exclusion_matcher(directory: Path) -> re.Pattern:
    """One expression that matches the letter form of every excluded term."""
    source, = PROFANITY_LIST.files
    exclusions = directory / "en.json"
    subprocess.run(["curl", "-fsSL", source.url, "-o", exclusions], check=True)
    return re.compile("|".join(patterns(exclusions)))


def filter_words(directory: Path) -> dict:
    source, = PROFANITY_LIST.files
    matcher = exclusion_matcher(directory)
    removed_rows = {}
    for name in ("lexicon-v1.tsv", "common-words-v1.txt", *SEARCHED_INSIDE):
        path = directory / name
        is_excluded = matcher.search if name in SEARCHED_INSIDE else matcher.fullmatch
        rows = path.read_text(encoding="utf-8").splitlines(keepends=True)
        kept = [row for row in rows if not is_excluded(letter_form(row.partition("\t")[0]))]
        path.write_text("".join(kept), encoding="utf-8")
        removed_rows[name] = len(rows) - len(kept)
    return {"source": source.url, "removed_rows": removed_rows}


if __name__ == "__main__":
    print(json.dumps(filter_words(Path(sys.argv[1]))))
