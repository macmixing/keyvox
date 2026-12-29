#!/usr/bin/env python3
"""Picks short sentences that are right as they stand, so both styles learn to leave them alone.

The sources are files with one sentence per line, such as those of the Common Voice sentence
collection.
"""
import argparse
import random
import re

from filler_patterns import LIKE
from jsonl import write_jsonl
from message_faults import SLANG, message_fault
from slip_marks import STRAIGHT

FEWEST_WORDS, MOST_WORDS = 4, 30
# KeyVox writes these as digits, so a sentence that spells them out is not right as it stands.
SPELLED_NUMBER = re.compile(
    r"\b(?:ten|eleven|twelve|\w+teen|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety|hundred"
    r"|thousand|million|billion|percent|per cent|dollars?|euros?|pounds?|o'clock|half past"
    r"|quarter (?:past|to)|\w+-?(?:first|second|third|tieth|teenth))\b",
    re.I,
)
OLD_FASHIONED = re.compile(
    r"\b(?:thou|thee|thy|hath|doth|whilst|upon|shall|nay|quoth|ere|unto|behold|alas|sire|madam)\b",
    re.I,
)
# Digits, symbols, dashes, single quotation marks, abbreviations and initials.
UNUSUAL = re.compile(r"\d|[()/:_&@]|--| - |(?<!\w)'|'(?!\w)|\b[A-Z]{2,}\b|\b[A-Z]\.")
QUOTED_LEFT_OUT = 0.7


def is_usable(sentence):
    return (
        FEWEST_WORDS <= len(sentence.split()) <= MOST_WORDS
        and (sentence[:1].isupper() or sentence[:1] == '"')
        and re.search(r"[.?!]\"?$", sentence)
        and not message_fault(sentence)
        and not any(
            pattern.search(sentence)
            for pattern in (UNUSUAL, SPELLED_NUMBER, OLD_FASHIONED, LIKE, SLANG)
        )
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("sources", nargs="+", help="text files with one sentence per line")
    parser.add_argument("--output", required=True)
    parser.add_argument("--seed", type=int, required=True)
    parser.add_argument("--count", type=int, required=True, help="most sentences to write")
    args = parser.parse_args()

    rng = random.Random(args.seed)
    usable = set()
    for path in args.sources:
        with open(path, encoding="utf-8") as handle:
            for line in handle:
                sentence = line.strip().translate(STRAIGHT)
                # Too many of these sentences are quotes.
                if is_usable(sentence) and not (
                    '"' in sentence and rng.random() < QUOTED_LEFT_OUT
                ):
                    usable.add(sentence)
    sentences = sorted(usable)
    rng.shuffle(sentences)
    rows = [
        {"id": f"cv-{i:06d}", "casual": sentence, "polished": sentence}
        for i, sentence in enumerate(sentences[: args.count])
    ]
    write_jsonl(args.output, rows)
    print(len(usable), "usable,", len(rows), "written")


if __name__ == "__main__":
    main()
