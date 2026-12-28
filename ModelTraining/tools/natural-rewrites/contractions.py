#!/usr/bin/env python3
"""Keeps contractions in Polished. A spelled-out form stays only if the speaker said it that way."""
import argparse
import re

from jsonl import dictated_and_answer, read_jsonl, write_jsonl

WITH_NOT = {
    "is": "isn't", "are": "aren't", "was": "wasn't", "were": "weren't", "do": "don't",
    "does": "doesn't", "did": "didn't", "have": "haven't", "has": "hasn't", "had": "hadn't",
    "would": "wouldn't", "could": "couldn't", "should": "shouldn't", "will": "won't",
    "can": "can't",
}
WITH_PRONOUN = {
    "i am": "I'm", "you are": "you're", "we are": "we're", "they are": "they're", "he is": "he's",
    "she is": "she's", "it is": "it's", "that is": "that's", "there is": "there's",
    "i will": "I'll", "we will": "we'll", "you will": "you'll", "they will": "they'll",
    "i have": "I've", "we have": "we've", "you have": "you've", "they have": "they've",
    "what is": "what's", "let us": "let's",
}
NOT_PATTERN = re.compile(r"\b(" + "|".join(WITH_NOT) + r") ?not\b(?! only)", re.I)
# Nothing is shortened before punctuation, or after a question word, where the verb can be stressed.
PRONOUN_PATTERN = re.compile(
    r"(?<!\bwhat )(?<!\bwhere )(?<!\bhow )(?<!\bwho )"
    r"\b(" + "|".join(WITH_PRONOUN) + r")(?= [a-z0-9$])",
    re.I,
)


def with_capital_of(new, old):
    return new[0].upper() + new[1:] if old[0].isupper() else new


def contract(answer, dictated):
    said = re.sub(r"[^a-z' ]", " ", dictated.lower().replace("’", "'"))
    said = re.sub(r"\s+", " ", said)

    def was_said(words):
        return re.search(r"\b" + words + r"\b", said)

    def shorten_not(match):
        verb = match[1].lower()
        if was_said(verb + " ?not"):
            return match[0]
        return with_capital_of(WITH_NOT[verb], match[1])

    def shorten_pronoun(match):
        words = match[1].lower()
        helper_follows = re.match(r" (?:been|got|had|\w+ed)\b", answer[match.end() :])
        if was_said(words) or (words.endswith("have") and not helper_follows):
            return match[0]
        return with_capital_of(WITH_PRONOUN[words], match[1])

    if not was_said("i am not"):
        answer = re.sub(r"\bI am not\b", "I'm not", answer)
    answer = NOT_PATTERN.sub(shorten_not, answer)
    return PRONOUN_PATTERN.sub(shorten_pronoun, answer)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", help="Polished training rows")
    parser.add_argument("output", help="rows to write, which may be the source")
    args = parser.parse_args()

    rows = read_jsonl(args.source)
    changed = 0
    for row in rows:
        dictated, answer = dictated_and_answer(row)
        shorter = contract(answer, dictated)
        changed += shorter != answer
        row["messages"][2]["content"] = shorter
    write_jsonl(args.output, rows)
    print(len(rows), "rows, shortened", changed)


if __name__ == "__main__":
    main()
