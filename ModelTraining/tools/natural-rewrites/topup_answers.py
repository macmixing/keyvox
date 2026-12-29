#!/usr/bin/env python3
"""Makes the training sets of rounds p and t, which follow round n.

They practice swearing that is repeated on purpose, amounts in lists and rates, and periods where a
speaker only paused. The rest is a sample of the earlier rounds and every sound-alike row.
"""
import argparse
import os
import random
import re
from collections import Counter

import blocked_words
from answer_facts import DOLLARS_AND_CENTS, swear_counts
from corrupt import damage, init_common
from jsonl import chat_row, read_jsonl, read_training_pairs, write_jsonl
from mix import read_prompt
from overlap import TestMessages, add_test_file_options
from row_filters import defect

SWEARING_KINDS = {"echo", "curse", "swear"}
AMOUNT_IN_LIST = DOLLARS_AND_CENTS + r", an? "
RATE = DOLLARS_AND_CENTS + r" an? "
AMOUNT_BEFORE_THING = DOLLARS_AND_CENTS + r",? an? "
# Most rows with a pause period, of round n, and of the rounds before it.
MOST_ROWS = {"casual": (5000, 6500, 2500), "polished": (1500, 8000, 1500)}
LIST_COPIES = 8
COPIES = 2


def with_thousands_commas(text):
    return re.sub(r"\$(\d{4,})\b", lambda match: f"${int(match[1]):,}", text)


def usable(kind, text, tests):
    """Whether a message of gen_spots.py is well formed and holds the spot it was asked for."""
    if (
        "\n" in text
        or re.search(r"[—–;…*#]|\.\.\.|[^\x00-\x7f]", text)
        or not re.search(r"[.!?]$", text)
        or len(text.split()) > 70
        or tests.overlap(text)
        or blocked_words.holds_blocked_word(text)
    ):
        return False
    if kind in SWEARING_KINDS:
        return sum(swear_counts(text).values()) >= (1 if kind == "curse" else 2)
    if kind == "list":
        return bool(re.search(AMOUNT_IN_LIST, text))
    return bool(re.search(RATE, text) and not re.search(AMOUNT_IN_LIST, text))


def other_amount(rng):
    n = rng.choice(
        [
            rng.randint(2, 19) * 5,
            rng.randint(2, 19) * 50,
            rng.randint(10, 99) * 100,
            rng.randint(10, 90) * 1000,
        ]
    )
    return f"${n:,}"


def spot_rows(messages, tests, rng):
    """Dictated versions of the messages of gen_spots.py."""
    rows, made, seen = [], Counter(), set()
    for message in messages:
        kind, text = message["kind"], with_thousands_commas(message["clean"])
        if text in seen or not usable(kind, text, tests):
            continue
        seen.add(text)
        swearing = kind in SWEARING_KINDS
        for copy in range(LIST_COPIES if kind == "list" else COPIES):
            answer = text
            if kind == "list" and copy:
                answer = re.sub(DOLLARS_AND_CENTS, lambda _: other_amount(rng), text, count=1)
            if swearing:
                mode = rng.choice(["ok", "light", "breaks", "mess", "runon"])
                filler_rate = rng.choice([0, 0, 0.03, 0.06])
            else:
                mode, filler_rate = rng.choice(["ok", "ok", "light", "breaks"]), 0
            dictated = damage(answer, rng, mode, filler_rate, 0)
            # The amount and what follows it stay as dictated, so the comma itself is the signal.
            if not swearing and re.findall(AMOUNT_BEFORE_THING, dictated) != re.findall(
                AMOUNT_BEFORE_THING, answer
            ):
                dictated = answer
            if swear_counts(answer) - swear_counts(dictated):
                continue
            rows.append((dictated, answer))
            made[kind] += 1
    return rows, made


def plain(word):
    return re.sub(r"[^a-z0-9$']", "", word.lower())


def has_pause_period(dictated, answer):
    """Whether the dictation has a period between two words that the answer keeps together."""
    said, written = re.findall(r"\S+", dictated), re.findall(r"\S+", answer)
    neighbors = {(plain(first), plain(second)) for first, second in zip(written, written[1:])}
    endings = {
        (plain(first), plain(second))
        for first, second in zip(written, written[1:])
        if first[-1:] in ".?!"
    }
    return any(
        first[-1:] == "."
        and (plain(first), plain(second)) in neighbors
        and (plain(first), plain(second)) not in endings
        for first, second in zip(said, said[1:])
    )


def rejected_answers(answers, verdicts, style):
    by_id = {row["id"]: row for row in answers}
    return {
        by_id[row_id][style].strip()
        for row_id, answer_style, verdict in verdicts
        if answer_style == style and verdict.upper() != "OK" and by_id[row_id].get(style)
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("style", choices=["casual", "polished"])
    parser.add_argument("model_training", help="the repository's ModelTraining folder")
    parser.add_argument("round_n", help="training rows of round n")
    parser.add_argument("answers", help="rows that round n was made from")
    parser.add_argument("verdicts", help="written by verify_answers.py")
    parser.add_argument("output", help="folder for train.jsonl")
    parser.add_argument("seed", type=int)
    parser.add_argument("--spots", nargs="+", required=True, help="written by gen_spots.py")
    parser.add_argument("--older", nargs="+", required=True, help="training rows of older rounds")
    parser.add_argument(
        "--blocked-words",
        required=True,
        help="words or regular expressions, one per line, that no message may hold",
    )
    add_test_file_options(parser)
    args = parser.parse_args()

    rng = random.Random(args.seed)
    os.makedirs(args.output, exist_ok=True)
    blocked_words.load(args.blocked_words)
    tests = TestMessages(args.model_training, args.test_files, args.loose_test_files)
    messages = [row for path in args.spots for row in read_jsonl(path)]
    round_n = read_training_pairs(args.round_n)
    init_common(
        [message["clean"] for message in messages] * 2 + [answer for _, answer in round_n[:6000]]
    )
    spots, made = spot_rows(messages, tests, rng)

    older = [
        row
        for row in dict.fromkeys(row for path in args.older for row in read_training_pairs(path))
        if not defect(*row) and not tests.overlap(row[1])
    ]
    pauses = [row for row in older if "\n" not in row[0] and has_pause_period(*row)]
    rng.shuffle(pauses)

    answers = read_jsonl(args.answers)
    rejected = rejected_answers(answers, read_jsonl(args.verdicts), args.style)
    kept = [
        row
        for row in round_n
        if not any(text.strip() in rejected for text in [row[1], *row[1].split("\n\n")])
    ]
    from_sound_alikes = {row["base"].strip() for row in answers if row["src"] == "alike"}
    sound_alikes = [row for row in kept if row[0].strip() in from_sound_alikes]
    general = [row for row in kept if row[0].strip() not in from_sound_alikes]
    for rows in (general, sound_alikes, older):
        rng.shuffle(rows)

    most_pauses, most_general, most_older = MOST_ROWS[args.style]
    rows = spots + pauses[:most_pauses] + general[:most_general] + older[:most_older]
    rows += sound_alikes
    rng.shuffle(rows)
    system = read_prompt(args.model_training, args.style)
    write_jsonl(args.output + "/train.jsonl", [chat_row(system, *row) for row in rows])
    print("rejected answers left out", len(round_n) - len(kept))
    print(args.style, dict(made), "pauses", len(pauses), "sound-alikes", len(sound_alikes))
    print("total", len(rows))


if __name__ == "__main__":
    main()
