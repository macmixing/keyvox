#!/usr/bin/env python3
"""Puts the sentence breaks of the finished answers where they were meant.

Where the same two words stand side by side in the finished message, the break, comma or nothing
between them there is used in the answer too. Casual also follows the Polished answer. The answers
that verify_answers.py rejected are removed.
"""
import argparse
import json
import re
from collections import Counter

from jsonl import read_jsonl

ENDING = re.compile(r"[.,!?]+$")
ABBREVIATION = re.compile(r"(?:[ap]\.m|\b(?:Mr|Mrs|Ms|Dr|St|Ave))\.$")


def plain(word):
    return re.sub(r"[^a-z0-9$']", "", word.lower())


def ending(word):
    match = ENDING.search(word)
    return match[0] if match else ""


def ends_sentence(punctuation):
    return punctuation[-1:] in (".", "?", "!")


def with_case_of(word, other):
    """The word with its first letter as large or small as the first letter of the other one."""
    letter = re.search(r"[^\W\d_]", other)
    change = str.upper if letter and letter[0].isupper() else str.lower
    return re.sub(r"[^\W\d_]", lambda match: change(match[0]), word, count=1)


def seams(text):
    """What stands between two words that follow each other only once, and the second word."""
    words = re.findall(r"\S+", text)
    pairs = list(zip(words, words[1:]))
    counts = Counter((plain(first), plain(second)) for first, second in pairs)
    return {
        (plain(first), plain(second)): (ending(first), second)
        for first, second in pairs
        if plain(first) and plain(second) and counts[plain(first), plain(second)] == 1
    }


def fix(text, reference, join_only):
    """The text with the breaks of the reference, and how many it joined and split."""
    meant, written = seams(reference), seams(text)
    parts = re.split(r"(\s+)", text)
    joined = split = 0
    for i in range(0, len(parts) - 2, 2):
        first, space, second = parts[i : i + 3]
        seam = plain(first), plain(second)
        if seam not in written or seam not in meant or "\n" in space:
            continue
        punctuation, meant_second = meant[seam]
        breaks, should_break = ends_sentence(ending(first)), ends_sentence(punctuation)
        if breaks == should_break or (breaks and ABBREVIATION.search(first)):
            continue
        if breaks:
            parts[i] = ENDING.sub("", first) + punctuation
            parts[i + 2] = with_case_of(second, meant_second)
            joined += 1
        elif not join_only:
            parts[i] = ENDING.sub("", first) + punctuation
            parts[i + 2] = second[:1].upper() + second[1:]
            split += 1
    return "".join(parts), joined, split


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", help="rows written by check_answers.py")
    parser.add_argument("verdicts", help="written by verify_answers.py")
    parser.add_argument("output")
    args = parser.parse_args()

    rejected = {
        (row_id, style)
        for row_id, style, verdict in read_jsonl(args.verdicts)
        if verdict.upper() != "OK"
    }
    counts = Counter()
    with open(args.output, "w", encoding="utf-8") as output:
        for row in read_jsonl(args.source):
            written = [
                style
                for style in ("polished", "casual")
                if row.get(style) and row.get("fixed") != style
            ]
            for style in written:
                # Polished may join sentences itself, so there the message only takes breaks out.
                references = [(row["clean"], style == "polished")]
                if style == "casual" and row.get("polished"):
                    references.append((row["polished"], True))
                for reference, join_only in references:
                    text, joined, split = fix(row[style], reference, join_only)
                    if text != row[style]:
                        counts[style + " joined"] += joined
                        counts[style + " split"] += split
                        row[style] = text
            for style in ("polished", "casual"):
                if (row["id"], style) in rejected and row.get("fixed") != style:
                    row[style] = None
                    counts[style + " rejected"] += 1
            output.write(json.dumps(row, ensure_ascii=False) + "\n")
    print(dict(counts))


if __name__ == "__main__":
    main()
