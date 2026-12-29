#!/usr/bin/env python3
"""Joins the finished answers with older rows into the training set of round n.

It also adds long dictations, the rows of forms.py and rows of the existing datasets. Rows with a
defect of row_filters.py or with words of a test message are left out.
"""
import argparse
import collections
import os
import random
import re

from jsonl import chat_row, read_jsonl, read_training_pairs, write_jsonl
from mix import existing_rows, read_prompt
from overlap import TestMessages, add_test_file_options
from row_filters import defect

MESSAGES_PER_LONG = 14
EXISTING_SHARE = 0.12
MOST_VALIDATION_ROWS = 400


def recording_id(row):
    """The recording behind a row, so that both transcripts of it stay together."""
    return row["id"] if row["src"] == "alike" else row["id"].rstrip("pw")


def finished_answers(path, style, tests, counts):
    """(recording, dictated text, finished answer) for each usable row."""
    answers = []
    for row in read_jsonl(path):
        answer, dictated = row.get(style), row["base"].strip()
        if not answer or not dictated:
            continue
        reason = (
            "test overlap" if tests.overlap(row["clean"], answer) else defect(dictated, answer)
        )
        if reason:
            counts[reason] += 1
        else:
            answers.append((recording_id(row), dictated, answer))
    return answers


def older_rows(paths, tests, counts):
    rows = []
    for row in dict.fromkeys(row for path in paths for row in read_training_pairs(path)):
        reason = defect(*row) or ("test overlap" if tests.overlap(row[1]) else None)
        if reason:
            counts["older " + reason] += 1
        else:
            rows.append(row)
    return rows


def long_dictations(rows, rng):
    """Several messages dictated in one go."""
    short = [
        row
        for row in rows
        if 10 <= len(row[1].split()) <= 70
        and "\n" not in row[1]
        and re.search(r"[.!?]$", row[0])
    ]
    out = []
    for _ in range(len(rows) // MESSAGES_PER_LONG):
        picked = rng.sample(short, rng.choice([2, 2, 3, 4, 5]))
        separator = rng.choice([" ", "\n\n"])
        out.append(tuple(separator.join(texts) for texts in zip(*picked)))
    return out


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("style", choices=["casual", "polished"])
    parser.add_argument("answers", help="rows written by check_answers.py or sentence_breaks.py")
    parser.add_argument("model_training", help="the repository's ModelTraining folder")
    parser.add_argument("output", help="folder for train.jsonl and valid.jsonl")
    parser.add_argument("seed", type=int)
    parser.add_argument("--older", nargs="+", required=True, help="training rows of older rounds")
    parser.add_argument("--most-older", type=int, required=True, help="older rows to keep")
    parser.add_argument("--forms", required=True, help="rows written by forms.py")
    add_test_file_options(parser)
    args = parser.parse_args()

    rng = random.Random(args.seed)
    os.makedirs(args.output, exist_ok=True)
    system = read_prompt(args.model_training, args.style)
    tests = TestMessages(args.model_training, args.test_files, args.loose_test_files)
    counts = collections.Counter()

    answers = finished_answers(args.answers, args.style, tests, counts)
    recordings = sorted({recording for recording, _, _ in answers})
    rng.shuffle(recordings)
    held = set(recordings[: max(40, len(recordings) // 40)])
    valid = [tuple(row) for recording, *row in answers if recording in held]
    new = [tuple(row) for recording, *row in answers if recording not in held]

    older = older_rows(args.older, tests, counts)
    rng.shuffle(older)
    older = older[: args.most_older]
    long = long_dictations(new, rng)
    forms = [row for row in read_training_pairs(args.forms) if not defect(*row)]
    existing = existing_rows(args.model_training, args.style, rng, counts, defect)
    existing *= max(1, round((len(new) + len(older)) * EXISTING_SHARE / max(1, len(existing))))

    train = new + long + older + forms + existing
    rng.shuffle(train)
    for name, rows in (("train", train), ("valid", valid[:MOST_VALIDATION_ROWS])):
        write_jsonl(f"{args.output}/{name}.jsonl", [chat_row(system, *row) for row in rows])
    print(args.style, "new", len(new), "long", len(long), "older", len(older), "forms", len(forms))
    print("existing", len(existing), "total", len(train), "valid", len(valid))
    print("left out", dict(counts))


if __name__ == "__main__":
    main()
