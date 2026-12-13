"""Apply the typing models' pinned English exclusions to pronunciation data."""

import re
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "KeyVoxTypingModels"))
from offensive_words import letter_form, patterns
from sources import PROFANITY_LIST


def filter_words(directory: Path) -> None:
    source, = PROFANITY_LIST.files
    exclusions = directory / "en.json"
    subprocess.run(["curl", "-fsSL", source.url, "-o", exclusions], check=True)
    matcher = re.compile("|".join(patterns(exclusions)))
    for name in ("lexicon-v1.tsv", "common-words-v1.txt"):
        path = directory / name
        rows = path.read_text(encoding="utf-8").splitlines(keepends=True)
        kept = [row for row in rows if not matcher.fullmatch(letter_form(row.partition("\t")[0]))]
        path.write_text("".join(kept), encoding="utf-8")
        print(f"{name}: excluded {len(rows) - len(kept)} rows using {source.url}")


if __name__ == "__main__":
    filter_words(Path(sys.argv[1]))
