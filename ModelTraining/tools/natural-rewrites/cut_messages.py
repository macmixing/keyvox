#!/usr/bin/env python3
"""Cuts one to three sentences out of every longer message, to have more short ones.

The Polished version is cut along only when its sentences line up with those of the message.
"""
import argparse
import random
import re

from jsonl import read_jsonl, write_jsonl
from message_sentences import message_sentences

FEWEST_SENTENCES = 4
FEWEST_WORDS = 4
# The part of a Polished sentence's words that the sentence it came from has to hold.
SHARED_WORDS = 0.45
# A cut of one or two sentences is made twice as often as one of three.
SENTENCE_COUNTS = [1, 1, 2, 2, 3]


def line_up(sentences, polished):
    def words(text):
        return set(re.findall(r"[a-z']+", text.lower()))

    return len(sentences) == len(polished) and all(
        len(words(before) & words(after)) >= SHARED_WORDS * len(words(after))
        for before, after in zip(sentences, polished)
    )


def cut(row, rng):
    sentences = message_sentences(row["casual"])
    polished = message_sentences(row["polished"] or "")
    if len(sentences) < FEWEST_SENTENCES:
        return None
    count = rng.choice(SENTENCE_COUNTS)
    start = rng.randrange(len(sentences) - count + 1)
    text = " ".join(sentences[start : start + count])
    if text.count('"') % 2 or len(text.split()) < FEWEST_WORDS:
        return None
    edited = None
    if line_up(sentences, polished):
        edited = " ".join(polished[start : start + count])
        if edited.count('"') % 2:
            edited = None
    return {"id": row["id"] + "-cut", "casual": text, "polished": edited or None}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("messages")
    parser.add_argument("output")
    parser.add_argument("seed", type=int)
    args = parser.parse_args()

    rng = random.Random(args.seed)
    rows = [row for row in (cut(row, rng) for row in read_jsonl(args.messages)) if row]
    write_jsonl(args.output, rows)
    print(len(rows), "short messages,", sum(bool(row["polished"]) for row in rows), "with Polished")


if __name__ == "__main__":
    main()
