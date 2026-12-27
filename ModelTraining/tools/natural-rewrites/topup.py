#!/usr/bin/env python3
"""Makes the short top-up set: rows of the last two rounds, plus rows for forms they lack.

The made rows cover split hundred-thousand amounts, a real stop between two short sentences, a
leading "like" that stays put, and the existing datasets' habitual "be" rows.
"""
import argparse
import glob
import os
import random
import re

from answer_facts import DOLLARS
from jsonl import chat_row, read_jsonl, write_jsonl
from overlap import app_check_keys, holds_answer, overlap_keys, test_file_keys, validation_keys

MOST_ROWS = {"amount": 450, "stop": 450, "like": 200, "be": 80}
BE_COPIES = 3


def split_amounts(pairs, rng):
    """"A hundred and N,000 dollars".

    The app's dictation cleanup writes only the second half of such an amount as digits.
    """
    out, seen = [], set()
    for dictated, answer in pairs:
        amounts = re.findall(DOLLARS, answer)
        if len(amounts) != 1 or re.findall(DOLLARS, dictated) != amounts:
            continue
        old = amounts[0]
        escaped = re.escape(old)
        if (
            not re.fullmatch(r"\$\d{1,3},000", old)
            or answer in seen
            or re.search(escaped + r"[\d.,]*\d|" + escaped + r" (million|thousand|k\b)", answer)
        ):
            continue
        seen.add(answer)
        n = rng.choice([x for x in range(1, 100) if x != 5])
        lead = rng.choice(["a hundred and ", "a hundred and ", "one hundred and "])
        said = re.sub(r"\b[Aa]n? (?=" + escaped + ")", "", dictated)
        if said.startswith(old):
            lead = lead.capitalize()
        out.append(
            (said.replace(old, f"{lead}{n},000 dollars"), answer.replace(old, f"$1{n:02d},000"))
        )
    return out


def paired_sentences(pairs, rng):
    """Two short finished sentences keep the stop between them."""
    by_answer = {}
    for dictated, answer in pairs:
        if (
            2 <= len(answer.split()) <= 8
            and "\n" not in answer
            and re.search(r"[.!?]$", answer)
            and re.search(r"[.!?]$", dictated)
            and dictated[:1].isupper()
            and len(re.findall(r"[.!?](?:\s|$)", answer)) == 1
        ):
            by_answer[answer] = (dictated, answer)
    sentences = list(by_answer.values())
    rng.shuffle(sentences)
    return [
        (first[0] + " " + second[0], first[1] + " " + second[1])
        for first, second in zip(sentences[::2], sentences[1::2])
    ]


def leading_like(pairs):
    """A leading "like" is the speaker's voice in Casual."""
    out = []
    for dictated, answer in pairs:
        match = re.match(r"(But|And|So|Because) ([a-z])", answer)
        if (
            match
            and dictated.startswith(match[1] + " ")
            and dictated.split()[:3] == answer.split()[:3]
            and len(answer.split()) < 30
        ):
            old, new = match[1] + " ", match[1] + " like "
            out.append((dictated.replace(old, new, 1), answer.replace(old, new, 1)))
    return out


def habitual_be(model_training, style):
    """The existing datasets' rows such as "she be working"."""
    out = []
    for path in sorted(glob.glob(f"{model_training}/datasets/{style}/*/train.jsonl")):
        for row in read_jsonl(path):
            dictated, answer = (message["content"].strip() for message in row["messages"][1:3])
            if re.search(r"\b(you|he|she|they|we|I|[A-Z][a-z]+) be [a-z]+", dictated):
                out.append((dictated, answer))
    return out


def made_rows(style, pairs, model_training, test_keys, rng, held=frozenset()):
    """The made rows of every kind, without those that hold a test message or a held-out answer."""
    made = {"amount": split_amounts(pairs, rng), "stop": paired_sentences(pairs, rng)}
    if style == "casual":
        made["like"] = leading_like(pairs)
    made["be"] = habitual_be(model_training, style)

    extra = []
    for kind, rows in made.items():
        rows = [
            row
            for row in dict.fromkeys(rows)
            if not holds_answer(row[1], held)
            # The "be" rows were already in the datasets, so they are kept whole.
            and (kind == "be" or not (overlap_keys(row[0]) | overlap_keys(row[1])) & test_keys)
        ]
        rng.shuffle(rows)
        made[kind] = rows[: MOST_ROWS[kind]]
        extra += made[kind] * (BE_COPIES if kind == "be" else 1)
    print(style, {kind: len(rows) for kind, rows in made.items()})
    return extra


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("style", choices=["casual", "polished"])
    parser.add_argument("model_training", help="the repository's ModelTraining folder")
    parser.add_argument("round_d", help="training rows of round d")
    parser.add_argument("round_c", help="training rows of round c")
    parser.add_argument("output", help="folder for train.jsonl")
    parser.add_argument("seed", type=int)
    parser.add_argument(
        "--valid", required=True, help="validation rows, whose answers no row may hold"
    )
    parser.add_argument(
        "--test-files", nargs="*", default=[], help="test messages no made row may overlap"
    )
    args = parser.parse_args()
    os.makedirs(args.output, exist_ok=True)
    rng = random.Random(args.seed)

    test_keys = test_file_keys(args.test_files) | app_check_keys(args.model_training)
    round_d, round_c = (
        [row["messages"] for row in read_jsonl(path)] for path in (args.round_d, args.round_c)
    )
    system = round_d[0][0]["content"]
    held = validation_keys(args.valid)
    round_d, round_c = (
        [row for row in rows if not holds_answer(row[2]["content"], held)]
        for rows in (round_d, round_c)
    )
    pairs = [(row[1]["content"], row[2]["content"]) for row in round_d + round_c]

    extra = made_rows(args.style, pairs, args.model_training, test_keys, rng, held)
    general = rng.sample(round_d, 6000) + rng.sample(round_c, 2500)
    rows = [chat_row(system, *row) for row in extra] + [{"messages": row} for row in general]
    rng.shuffle(rows)
    write_jsonl(args.output + "/train.jsonl", rows)
    print("total", len(rows))


if __name__ == "__main__":
    main()
