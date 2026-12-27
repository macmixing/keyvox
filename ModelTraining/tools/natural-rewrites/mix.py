#!/usr/bin/env python3
"""Joins new pairs, long dictations and rows of the existing datasets into a training set.

The existing rows guard number forms and slang. Rows that share a five-word run with a test message
are left out.
"""
import argparse
import collections
import glob
import hashlib
import os
import random
import re

from jsonl import chat_row, read_jsonl, write_jsonl
from overlap import answer_key, overlap_keys, test_file_keys


def read_prompt(model_training, style):
    path = os.path.join(model_training, "prompts", style, f"{style}_runtime_short.txt")
    with open(path, encoding="utf-8") as handle:
        return handle.read().strip()


def read_pairs(path, style, test_keys):
    """(messages used, dictated text, finished text) for each row, and how many rows overlapped."""
    pairs, overlapping = [], 0
    for row in read_jsonl(path):
        answer, dictated = row.get(style), row["base"].strip()
        if answer and overlap_keys(answer) & test_keys:
            overlapping += 1
        elif answer and dictated:
            pairs.append((row["messages"], dictated, answer))
    return pairs, overlapping


def is_held_out(message):
    """Whether a message is for validation, which is one in fifty.

    The message itself decides, so every round holds out the same ones.
    """
    return int(hashlib.sha256(message.encode()).hexdigest(), 16) % 50 == 0


def split_pairs(pairs):
    """The rows whose messages are all practiced, and those whose messages are all held out.

    A row that mixes the two is in neither.
    """
    new, valid = [], []
    for messages, dictated, answer in pairs:
        held = [is_held_out(message) for message in messages]
        if all(held):
            valid.append((dictated, answer))
        elif not any(held):
            new.append((dictated, answer))
    return new, valid


def long_dictations(pairs, messages_per_row, rng):
    """Several messages said in one go, with and without paragraph breaks."""
    out = []
    short = [
        pair for pair in pairs if 12 <= len(pair[1].split()) <= 90 and "\n" not in pair[1]
    ]
    for _ in range(len(pairs) // messages_per_row):
        picked = rng.sample(short, rng.choice([2, 3, 4, 5, 6, 8]))
        separator = rng.choice([" ", " ", "\n\n"])
        if separator == " ":
            picked = [
                (dictated if re.search(r"[.!?]$", dictated) else dictated + ".", answer)
                for dictated, answer in picked
            ]
        out.append(
            (
                separator.join(dictated for dictated, _ in picked),
                separator.join(answer for _, answer in picked),
            )
        )
    return out


def badly_punctuated(answer):
    """Whether an existing answer teaches punctuation or capitals that are no longer wanted."""
    joined_sentences = (
        r"[a-z], (Let's|The|This|That|We|You|He|She|They|It|And|But|So|Can|Do|If|When|Then|Please)"
        r"\b"
    )
    without_times = answer.replace("a.m. ", "").replace("p.m. ", "")
    return bool(
        answer[:1].islower()
        or re.search(joined_sentences, answer)
        or re.search(r"[.!?] [a-z]", without_times)
        or not re.search(r"[.!?:][\"']?$", answer)
    )


def existing_rows(model_training, style, rng, dropped, unfit=None):
    """The usable rows of the existing datasets, with only a sample of the large base set.

    Rows that the unfit function gives a reason against are left out too.
    """
    out, seen = [], set()
    for path in sorted(glob.glob(f"{model_training}/datasets/{style}/*/train.jsonl")):
        dataset = path.split("/")[-2]
        rows = []
        for record in read_jsonl(path):
            content = {message["role"]: message["content"] for message in record["messages"]}
            row = (content["user"].strip(), content["assistant"].strip())
            if row in seen:
                continue
            seen.add(row)
            if badly_punctuated(row[1]) or (unfit and unfit(*row)):
                dropped["dropped " + dataset] += 1
                continue
            rows.append(row)
        if "base" in dataset:
            rng.shuffle(rows)
            rows = rows[: 500 if style == "casual" else 900]
        out += rows
    return out


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("style", choices=["casual", "polished"])
    parser.add_argument("pairs", help='pairs with the "base" text of the app\'s dictation cleanup')
    parser.add_argument("model_training", help="the repository's ModelTraining folder")
    parser.add_argument("output", help="folder for train.jsonl and valid.jsonl")
    parser.add_argument("seed", type=int)
    parser.add_argument(
        "--messages-per-long",
        type=int,
        default=9,
        help="add one long dictation for every this many messages",
    )
    parser.add_argument(
        "--test-files", nargs="*", default=[], help="test messages no training row may overlap"
    )
    args = parser.parse_args()
    rng = random.Random(args.seed)
    os.makedirs(args.output, exist_ok=True)
    system = read_prompt(args.model_training, args.style)

    pairs, overlapping = read_pairs(args.pairs, args.style, test_file_keys(args.test_files))
    new, valid = split_pairs(pairs)
    mixed = len(pairs) - len(new) - len(valid)

    long = long_dictations(new, args.messages_per_long, rng)
    dropped = collections.Counter()
    guards = existing_rows(args.model_training, args.style, rng, dropped)
    train = new + long + guards * max(1, round(len(new) * 0.14 / len(guards)))
    rng.shuffle(train)
    # A short answer can also be part of another message.
    practiced = "\n".join(answer_key(answer) for _, answer in train)
    held = len(valid)
    valid = [row for row in valid if answer_key(row[1]) not in practiced]
    for name, rows in (("train", train), ("valid", valid[:400])):
        write_jsonl(f"{args.output}/{name}.jsonl", [chat_row(system, *row) for row in rows])
    print("removed for test overlap", overlapping, "for mixing in a held-out message", mixed)
    print("validation answers removed because training holds them", held - len(valid))
    print(
        args.style, "new", len(new), "long", len(long), "guards", len(guards), "valid", len(valid),
        dict(dropped),
    )


if __name__ == "__main__":
    main()
