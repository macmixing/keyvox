#!/usr/bin/env python3
"""Makes the last short Casual set: a very short statement before a question keeps its period."""
import argparse
import os
import random
import re

from jsonl import chat_row, read_jsonl, write_jsonl
from overlap import holds_answer, validation_keys

# These statements were left out because a test message used them.
LEFT_OUT_WORDS = {"phase", "three"}


def is_one_sentence(text):
    return "\n" not in text and len(re.findall(r"[.!?](?:\s|$)", text)) == 1


def short_statements(pairs):
    """Short messages, and short first sentences of longer ones, that nothing was changed in."""
    found = set()
    for dictated, answer in pairs:
        match = re.match(r"([A-Z][^.!?\n,]{2,28}\.) ", answer + " ")
        if (
            match
            and 1 <= len(match[1].split()) <= 4
            and dictated.startswith(match[1])
            and not re.search(r"\b(Mr|Mrs|Ms|Dr|St)\.", match[1])
        ):
            found.add(match[1])
    return sorted(found)


def short_questions(pairs, most_words=10):
    return [
        (dictated, answer)
        for dictated, answer in pairs
        if is_one_sentence(answer)
        and answer.endswith("?")
        and dictated.endswith("?")
        and 3 <= len(answer.split()) <= most_words
        and dictated[:1].isupper()
    ]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("topup", help="training rows written by topup.py")
    parser.add_argument("round_d", help="training rows of round d")
    parser.add_argument("output", help="folder for train.jsonl")
    parser.add_argument(
        "--valid", required=True, help="validation rows, whose answers no row may hold"
    )
    args = parser.parse_args()
    os.makedirs(args.output, exist_ok=True)

    rng = random.Random(33)
    topup = read_jsonl(args.topup)
    system = topup[0]["messages"][0]["content"]
    by_answer = {}
    for row in read_jsonl(args.round_d):
        _, user, assistant = (message["content"] for message in row["messages"])
        by_answer[assistant] = (user, assistant)
    pairs = list(by_answer.values())

    statements, questions = short_statements(pairs), short_questions(pairs)
    rng.shuffle(statements)
    rng.shuffle(questions)
    statements = [
        text
        for text in statements
        if not LEFT_OUT_WORDS <= set(re.findall(r"[a-z]+", text.lower()))
    ]

    held = validation_keys(args.valid)
    made = []
    for i in range(500):
        statement = statements[i % len(statements)]
        dictated, answer = questions[(i * 7) % len(questions)]
        words = dictated.split()
        if rng.random() < 0.5 and not re.match(r"(uh|um)\b", words[0], re.I):
            words.insert(1, rng.choice(["uh", "um"]))
        answer = statement + " " + answer
        if not holds_answer(answer, held):
            made.append(chat_row(system, statement + " " + " ".join(words), answer))
    print(len(statements), "statements", len(questions), "questions")

    rows = made + rng.sample(topup, 3000)
    rng.shuffle(rows)
    write_jsonl(args.output + "/train.jsonl", rows)


if __name__ == "__main__":
    main()
