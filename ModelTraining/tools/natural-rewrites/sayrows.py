#!/usr/bin/env python3
"""Writes what a person would say out loud, with the finished versions beside it.

say.py reads the "say" text aloud. hear.py later pairs what was transcribed with the finished text.
"""
import argparse
import json
import random
import re

import blocked_words
import corrupt
import message_rules
import repairs
from message_rules import app_forms, checked_versions, good_clean, message_key, vary


def spoken_unit(versions, rng):
    """One message as it is said, with its finished and Polished versions and its key."""
    key = message_key(versions[0])
    clean, spoken, polished = vary(list(versions), rng) if rng.random() < 0.5 else versions
    draw = rng.random()
    if spoken and draw < 0.4:
        said = spoken
    elif draw < 0.62:
        said = repairs.repair(clean, rng) or clean
    else:
        said = clean
    # A message that already holds the teacher's disfluencies gets no more of them.
    add_more = said is clean or draw > 0.4
    said = corrupt.disfluency(said, rng, rng.choice([0, 0, 0.02, 0.05]) if add_more else 0)
    said = corrupt.loose(corrupt.spell(said, rng, rng.choice([0, 0.5])), rng)
    return said, clean, polished, key


def flatten(text, rng):
    """Drops commas, and sometimes sentence ends, so the voice runs the words together."""
    draw = rng.random()
    if draw < 0.55:
        return text
    text = re.sub(r"(?<=[A-Za-z]),(?= )", "", text)
    if draw < 0.78:
        return text
    return re.sub(r"(?<=[A-Za-z])[.!?](?= )", "", text)


def recording(units, rng):
    said = " ".join(re.sub(r"([^.!?])$", r"\1.", unit[0]) for unit in units)
    polished = [unit[2] for unit in units]
    return {
        "messages": [unit[3] for unit in units],
        "say": flatten(said, rng),
        "casual": " ".join(unit[1] for unit in units),
        "polished": " ".join(polished) if all(polished) else None,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output")
    parser.add_argument("seed", type=int)
    parser.add_argument("per_message", type=float, help="how often each message is used")
    parser.add_argument("sources", nargs="+", help="teacher rows, as build.py reads them")
    parser.add_argument("--blocked-words", help="words or patterns no message may hold")
    args = parser.parse_args()
    if args.blocked_words:
        blocked_words.load(args.blocked_words)

    rng = random.Random(args.seed)
    rows = message_rules.read_messages(args.sources)
    corrupt.init_common([row["clean"] for row in rows])
    messages = [app_forms(row["clean"]) for row in rows]
    repairs.init([text for text in messages if good_clean(text)], corrupt.COMMON_WORDS)

    usable = [
        versions
        for row, text in zip(rows, messages)
        if "\n" not in text and (versions := checked_versions(row))
    ]
    rng.shuffle(usable)
    whole, part = int(args.per_message), args.per_message % 1
    queue = usable * whole + usable[: int(len(usable) * part)]

    count = position = 0
    with open(args.output, "w", encoding="utf-8") as output:
        while position < len(queue):
            size = rng.choices([1, 2, 3, 4, 6], [62, 17, 10, 7, 4])[0]
            units = [spoken_unit(unit, rng) for unit in queue[position : position + size]]
            row = {"id": f"v{args.seed}-{count:05d}", **recording(units, rng)}
            output.write(json.dumps(row, ensure_ascii=False) + "\n")
            position += size
            count += 1
    print(len(usable), "messages ->", count, "recordings")


if __name__ == "__main__":
    main()
