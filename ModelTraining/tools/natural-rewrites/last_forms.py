#!/usr/bin/env python3
"""Makes the very short sets that follow rounds p and t, for forms the app's own checks cover.

These are split hundred-thousand amounts and a very short statement before a question. Polished also
gets an opening "okay, so" that carries nothing, and spoken forms that it writes out. The rest is
what the round before it practiced.
"""
import argparse
import random
import re

from jsonl import chat_row, dictated_and_answer, read_jsonl, read_training_pairs, write_jsonl
from nudge import LEFT_OUT_WORDS, short_questions, short_statements
from row_filters import COLLOQUIAL

SPLIT_AMOUNT = re.compile(r"hundred and \d+,000 dollars")
# A question often opens with a word of its own before the pause: "Hey, um can you".
QUESTION_OPENING = re.compile(r"(?:Hey|Yo|So|Okay|Oh|Wait|Dude|Bro|Man|Yeah|Well),? ")
EMPTY_OPENINGS = ["Okay, so ", "Okay, so ", "Okay so ", "Okay, ", "Well, ", "So, okay, "]
STATEMENTS = 500
OPENINGS = 500
MOST_AMOUNTS = 600
MOST_SPOKEN_FORMS = 900
GENERAL_ROWS = 5000


def lowercase_start(text):
    return text if text.startswith(("I ", "I'")) else text[0].lower() + text[1:]


def opened_questions(statements, questions, pairs, rng):
    """A statement, and then a question with an opening such as "Hey,"."""
    already_open = [
        row for row in questions if all(QUESTION_OPENING.match(text) for text in row)
    ]
    found = (QUESTION_OPENING.match(answer) for _, answer in pairs)
    openings = sorted({match[0].strip().rstrip(",") + "," for match in found if match})
    rows = []
    for i in range(STATEMENTS):
        statement = statements[(i * 3) % len(statements)]
        if i % 3 == 0:
            dictated, answer = already_open[i % len(already_open)]
        else:
            dictated, answer = questions[(i * 11) % len(questions)]
            if not QUESTION_OPENING.match(answer):
                opening = openings[i % len(openings)] + " "
                filler = rng.choice(["uh ", "um ", "uh ", ""])
                dictated = opening + filler + lowercase_start(dictated)
                answer = opening + lowercase_start(answer)
        rows.append((statement + " " + dictated, statement + " " + answer))
    return rows


def plain_questions(statements, questions, rng):
    """A statement, and then a question that half of the time has a filler in it."""
    rows = []
    for i in range(STATEMENTS):
        statement = statements[i % len(statements)]
        dictated, answer = questions[(i * 7) % len(questions)]
        words = dictated.split()
        if rng.random() < 0.5 and not re.match(r"(uh|um)\b", words[0], re.I):
            words.insert(1, rng.choice(["uh", "um"]))
        rows.append((statement + " " + " ".join(words), statement + " " + answer))
    return rows


def empty_openings(pairs, rng):
    """An opening that Polished drops, now and then with an "I guess" that stays."""
    plain = sorted(
        {
            (dictated, answer)
            for dictated, answer in pairs
            if re.match(r"(?:I|We|You|He|She|They|The|My|This|That|It) [a-z]", answer)
            and dictated.split()[:2] == answer.split()[:2]
            and len(answer.split()) < 70
        }
    )
    rng.shuffle(plain)
    rows = []
    for dictated, answer in plain[:OPENINGS]:
        hedge = "I guess " if rng.random() < 0.35 else ""
        opening = rng.choice(EMPTY_OPENINGS)
        rows.append(
            (
                opening + hedge + lowercase_start(dictated),
                hedge + lowercase_start(answer) if hedge else answer,
            )
        )
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("style", choices=["casual", "polished"])
    parser.add_argument("last_round", help="training rows of the round before")
    parser.add_argument("forms", nargs="+", help="rows written by forms.py")
    parser.add_argument("--output", required=True)
    parser.add_argument("--seed", type=int, required=True)
    args = parser.parse_args()

    polished = args.style == "polished"
    rng = random.Random(args.seed)
    last_round = read_jsonl(args.last_round)
    system = last_round[0]["messages"][0]["content"]
    pairs = [dictated_and_answer(row) for row in last_round]
    forms = list(dict.fromkeys(row for path in args.forms for row in read_training_pairs(path)))
    if polished:
        pairs, forms = (
            [row for row in rows if not COLLOQUIAL.search(row[1])] for rows in (pairs, forms)
        )
    amounts = [row for row in forms if SPLIT_AMOUNT.search(row[0])]

    statements = [
        text
        for text in short_statements(pairs)
        if LEFT_OUT_WORDS.isdisjoint(re.findall(r"[a-z]+", text.lower()))
    ]
    questions = sorted(set(short_questions(pairs, most_words=12)))
    rng.shuffle(statements)
    rng.shuffle(questions)
    stops = [] if polished else opened_questions(statements, questions, pairs, rng)
    stops += plain_questions(statements, questions, rng)

    openings, spoken_forms = [], []
    if polished:
        openings = empty_openings(pairs, rng)
        spoken_forms = [row for row in pairs if COLLOQUIAL.search(row[0])]
        rng.shuffle(spoken_forms)
        spoken_forms = spoken_forms[:MOST_SPOKEN_FORMS]
    general = rng.sample(pairs, GENERAL_ROWS)
    rng.shuffle(amounts)
    amounts = amounts[:MOST_AMOUNTS]

    rows = amounts + stops + openings + spoken_forms + general
    rng.shuffle(rows)
    write_jsonl(args.output, [chat_row(system, *row) for row in rows])
    print(args.style, "amounts", len(amounts), "stops", len(stops), "openings", len(openings))
    print("spoken forms", len(spoken_forms), "total", len(rows))


if __name__ == "__main__":
    main()
