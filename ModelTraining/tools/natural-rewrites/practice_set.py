#!/usr/bin/env python3
"""Joins the messages of write_as_heard.py with rows of the earlier rounds into a training set.

The rows have to carry the "base" text of the app's dictation cleanup. A message that is held out
for validation is held out in every version, also in a cut of it.
"""
import argparse
import hashlib
import os
import random
import re
from collections import Counter

import blocked_words
from answer_facts import swear_counts
from drop_addresses import holds_other_address
from filler_patterns import LIKE, YOU_KNOW
from jsonl import chat_row, read_jsonl, read_training_pairs, write_jsonl
from mix import read_prompt
from overlap import app_check_keys, test_file_keys, word_runs

SHUFFLE_SEED = 4
HELD_OUT_IN_1000 = 25
MOST_VALID = 600
# A message shares this many words in a row with a test message before it is left out. Shorter
# runs are everyday phrases, so they only count in a message that is little more than the run.
RUN = 7
SHORT_RUN = 6
SHORT_MESSAGE = 8


class TestRuns:
    def __init__(self, model_training, test_files):
        self.runs = test_file_keys(test_files, RUN)
        self.runs |= app_check_keys(model_training, SHORT_RUN)

    def overlap(self, text):
        text = text.replace("’", "'")
        return bool(
            word_runs(text, RUN) & self.runs
            or len(text.split()) < SHORT_MESSAGE
            and word_runs(text, SHORT_RUN) & self.runs
        )


def is_held_out(row_id):
    message_id = re.sub(r"(-cut)?-[a-z]$", "", row_id)
    return int(hashlib.md5(message_id.encode()).hexdigest(), 16) % 1000 < HELD_OUT_IN_1000


def rejection(style, dictated, answer, tests):
    if tests.overlap(answer):
        return "test overlap"
    if blocked_words.holds_blocked_word(dictated + " " + answer):
        return "blocked word"
    if style == "polished" and LIKE.search(answer) and '"' not in answer:
        return "filler left"
    if holds_other_address(dictated) or holds_other_address(answer):
        return "address"
    lost_swearing = swear_counts(dictated) - swear_counts(answer)
    if style == "casual" and sum(lost_swearing.values()) > 1:
        return "swearing lost"
    return None


def older_rows(paths, style, seen, outcomes):
    """The different rows of the earlier rounds that hold no filler the new messages leave out."""
    rows = []
    for path in paths:
        for row in read_training_pairs(path):
            if row in seen:
                continue
            seen.add(row)
            if style == "polished" and (LIKE.search(row[1]) or YOU_KNOW.search(row[1])):
                outcomes["older row with filler"] += 1
                continue
            rows.append(row)
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("style", choices=["casual", "polished"])
    parser.add_argument("sources", nargs="+", help='rows with the "base" text')
    parser.add_argument("--model-training", required=True, help="the ModelTraining folder")
    parser.add_argument("--output", required=True, help="folder for train.jsonl and valid.jsonl")
    parser.add_argument("--older", nargs="*", default=[], help="train.jsonl of earlier rounds")
    parser.add_argument(
        "--keep-older", type=int, help="how many different older rows to use. All by default"
    )
    parser.add_argument("--blocked-words", help="file with words that no row may hold")
    parser.add_argument("--test-files", nargs="*", default=[], help="test messages to keep out")
    args = parser.parse_args()
    if args.blocked_words:
        blocked_words.load(args.blocked_words)

    rng = random.Random(SHUFFLE_SEED)
    tests = TestRuns(args.model_training, args.test_files)
    outcomes, seen, train, valid = Counter(), set(), [], []
    for path in args.sources:
        for source in read_jsonl(path):
            row = (source["base"].strip(), source.get(args.style))
            if not all(row) or row in seen:
                continue
            seen.add(row)
            reason = rejection(args.style, *row, tests)
            if reason:
                outcomes[reason] += 1
            else:
                (valid if is_held_out(source["id"]) else train).append(row)

    older = older_rows(args.older, args.style, seen, outcomes)
    rng.shuffle(older)
    older = older[: args.keep_older]
    outcomes.update(new=len(train), older=len(older), held_out=len(valid))
    train += older
    rng.shuffle(train)
    rng.shuffle(valid)
    os.makedirs(args.output, exist_ok=True)
    system = read_prompt(args.model_training, args.style)
    for name, rows in (("train", train), ("valid", valid[:MOST_VALID])):
        write_jsonl(f"{args.output}/{name}.jsonl", [chat_row(system, *row) for row in rows])
    print(args.style, len(train), "rows,", dict(outcomes))


if __name__ == "__main__":
    main()
