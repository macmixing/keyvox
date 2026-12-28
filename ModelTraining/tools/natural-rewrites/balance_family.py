#!/usr/bin/env python3
"""Evens out family words, because the teacher writes "mother-in-law" far more often than "mother".

An adapter would learn to finish the word by itself. Two of three such rows get the plain word, in
the dictation and the answer alike. A row where only the answer has the longer word is dropped.
"""
import argparse
import random
import re

from jsonl import dictated_and_answer, read_jsonl, write_jsonl

# A relative can also be "in law school".
IN_LAW = re.compile(
    r"\b(mother|father|sister|brother|son|daughter|parents?)(s?)([- ])in\3?[- ]?law(s?)\b"
    r"(?![- ]school)",
    re.I,
)
PLAIN_SHARE = 0.67


def without_in_law(text):
    return IN_LAW.sub(lambda match: match[1] + (match[2] or match[4]), text)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", help="training rows")
    parser.add_argument("output", help="rows to write, which may be the source")
    parser.add_argument("seed", type=int)
    args = parser.parse_args()

    rng = random.Random(args.seed)
    rows = read_jsonl(args.source)
    kept, plain = [], 0
    for row in rows:
        dictated, answer = dictated_and_answer(row)
        if IN_LAW.search(dictated):
            if rng.random() < PLAIN_SHARE:
                for message in row["messages"][1:]:
                    message["content"] = without_in_law(message["content"])
                plain += 1
        elif IN_LAW.search(answer):
            continue
        kept.append(row)
    write_jsonl(args.output, kept)
    print(len(rows), "rows, made plain", plain, "dropped", len(rows) - len(kept))


if __name__ == "__main__":
    main()
