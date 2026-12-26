#!/usr/bin/env python3
"""Sets whole recorded messages aside as a test, so nothing in the test was ever practiced."""
import argparse
import collections
import random

from jsonl import read_jsonl, write_jsonl
from overlap import word_runs


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("heard", help="pairs written by hear.py")
    parser.add_argument("train_output")
    parser.add_argument("test_output")
    parser.add_argument("per_recognizer", type=int, help="test messages for each dictation model")
    args = parser.parse_args()

    rows = read_jsonl(args.heard)
    candidates = [row for row in rows if row.get("polished") and len(row["text"].split()) >= 8]
    random.Random(12).shuffle(candidates)
    test, counts, used = [], collections.Counter(), set()
    for row in candidates:
        message = row["id"][:-1]
        if (
            counts[row["mode"]] < args.per_recognizer
            and message not in used
            and row["text"] != row["casual"]
        ):
            test.append(row)
            counts[row["mode"]] += 1
            used.add(message)

    test_runs = set().union(*[word_runs(row["casual"]) for row in test])
    train = [row for row in rows if not word_runs(row["casual"]) & test_runs]
    write_jsonl(args.train_output, train)
    write_jsonl(
        args.test_output,
        [
            {
                "id": row["id"],
                "category": row["mode"],
                "text": row["text"],
                "casual": [row["casual"]],
                "polished": [row["polished"]],
                "keep": [],
                "forbid_casual": [],
                "forbid_polished": [],
            }
            for row in test
        ],
    )
    print("rows", len(rows), "practice", len(train), "test", dict(counts))


if __name__ == "__main__":
    main()
