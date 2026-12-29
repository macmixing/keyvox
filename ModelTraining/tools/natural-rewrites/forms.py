#!/usr/bin/env python3
"""Makes the made rows of topup.py on their own, for mix_answers.py and last_forms.py."""
import argparse
import random

from jsonl import chat_row, dictated_and_answer, read_jsonl, write_jsonl
from overlap import app_check_keys, test_file_keys
from topup import made_rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("style", choices=["casual", "polished"])
    parser.add_argument("model_training", help="the repository's ModelTraining folder")
    parser.add_argument("sources", nargs="+", help="training rows to make them from")
    parser.add_argument("--output", required=True)
    parser.add_argument("--seed", type=int, required=True)
    parser.add_argument(
        "--test-files", nargs="*", default=[], help="test messages no made row may overlap"
    )
    args = parser.parse_args()

    rng = random.Random(args.seed)
    test_keys = test_file_keys(args.test_files) | app_check_keys(args.model_training)
    source = [row for path in args.sources for row in read_jsonl(path)]
    system = source[0]["messages"][0]["content"]
    pairs = [dictated_and_answer(row) for row in source]
    rows = made_rows(args.style, pairs, args.model_training, test_keys, rng)
    rng.shuffle(rows)
    write_jsonl(args.output, [chat_row(system, *row) for row in rows])
    print("total", len(rows))


if __name__ == "__main__":
    main()
