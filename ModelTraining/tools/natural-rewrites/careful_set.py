#!/usr/bin/env python3
"""Makes the training set of Polished round r, which holds the voice of the earlier rounds.

It joins every sound-alike row and rows with amounts to careful rows of the older rounds, and adds
split hundred-thousand amounts and swearing from the last set.
"""
import argparse
import random
import re

from answer_facts import DOLLARS_AND_CENTS, swear_counts
from contractions import contract
from jsonl import chat_row, dictated_and_answer, read_jsonl, read_training_pairs, write_jsonl
from last_forms import SPLIT_AMOUNT
from overlap import TestMessages, add_test_file_options
from row_filters import defect

AMOUNT_BEFORE_THING = re.compile(DOLLARS_AND_CENTS + r",? an? ")
MOST_AMOUNTS = 1000
MOST_OLDER = 8000
MOST_SWEARING = 500


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("model_training", help="the repository's ModelTraining folder")
    parser.add_argument("answers", help="rows that round n was made from")
    parser.add_argument("topup", help="training rows of topup_answers.py, after contractions.py")
    parser.add_argument("last_set", help="training rows of the round before")
    parser.add_argument("output")
    parser.add_argument("seed", type=int)
    parser.add_argument("--older", nargs="+", required=True, help="training rows of older rounds")
    add_test_file_options(parser)
    args = parser.parse_args()

    rng = random.Random(args.seed)
    tests = TestMessages(args.model_training, args.test_files, args.loose_test_files)
    from_sound_alikes = {
        row["base"].strip() for row in read_jsonl(args.answers) if row["src"] == "alike"
    }
    topup = list(dict.fromkeys(read_training_pairs(args.topup)))
    sound_alikes = [row for row in topup if row[0].strip() in from_sound_alikes]
    amounts = [row for row in topup if AMOUNT_BEFORE_THING.search(row[1])]
    older = dict.fromkeys(
        (dictated, contract(answer, dictated))
        for path in args.older
        for dictated, answer in read_training_pairs(path)
    )
    older = [row for row in older if not defect(*row) and not tests.overlap(row[1])]
    last_set = read_jsonl(args.last_set)
    system = last_set[0]["messages"][0]["content"]
    last = [dictated_and_answer(row) for row in last_set]
    for rows in (older, last, amounts):
        rng.shuffle(rows)

    split_amounts = [row for row in last if SPLIT_AMOUNT.search(row[0])]
    swearing = [row for row in last if swear_counts(row[0])][:MOST_SWEARING]
    rows = sound_alikes + amounts[:MOST_AMOUNTS] + older[:MOST_OLDER] + split_amounts + swearing
    rng.shuffle(rows)
    write_jsonl(args.output, [chat_row(system, *row) for row in rows])
    print("sound-alikes", len(sound_alikes), "amounts", len(amounts[:MOST_AMOUNTS]))
    print("split amounts", len(split_amounts), "swearing", len(swearing), "total", len(rows))


if __name__ == "__main__":
    main()
