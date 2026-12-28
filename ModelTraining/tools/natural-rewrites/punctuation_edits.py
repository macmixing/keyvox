#!/usr/bin/env python3
"""Uses the punctuation that gen_messages.py wrote, where every word came back unchanged.

ramble  <answers> <output>            the punctuated streams, as messages
list    <joined> <output>             the texts of joined messages that are worth punctuating again
apply   <joined> <output> [answers]   puts those edits into the joined messages, and gives the
                                      Polished versions the words back that show a feeling
"""
import argparse
import re

from jsonl import read_jsonl, write_jsonl
from kept_feelings import with_feelings

FEWEST_WORDS = 9
STYLES = ("casual", "polished")


def word_list(text):
    return re.findall(r"[a-z0-9$%@']+", text.lower().replace("’", "'"))


def same_words(before, after):
    """Whether only the punctuation between the words changed."""
    return (
        word_list(before) == word_list(after)
        and before.count("\n\n") == after.count("\n\n")
        and before.count('"') == after.count('"')
        and not re.search(r"[;—–…]|\.\.", after)
    )


def edit_id(row, style):
    return f"{row['id']}-{style}"


def punctuated_rambles(args):
    return [
        {"id": row["id"], "words": row["words"], "text": row["punctuated"]}
        for row in read_jsonl(args.source)
        if word_list(row["text"]) == word_list(row["punctuated"])
    ]


def texts_to_punctuate(args):
    return [
        {"id": edit_id(row, style), "text": row[style]}
        for row in read_jsonl(args.source)
        for style in STYLES
        if row[style] and len(row[style].split()) >= FEWEST_WORDS
    ]


def with_edits(args):
    answers = read_jsonl(args.answers) if args.answers else []
    edits = {row["id"]: row["punctuated"] for row in answers}
    rows = read_jsonl(args.source)
    for row in rows:
        for style in STYLES:
            edited = edits.get(edit_id(row, style))
            if row[style] and edited and same_words(row[style], edited):
                row[style] = edited
        if row["polished"]:
            row["polished"] = with_feelings(row["casual"], row["polished"])
    return rows


STEPS = {"ramble": punctuated_rambles, "list": texts_to_punctuate, "apply": with_edits}


def main():
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument("step", choices=list(STEPS))
    parser.add_argument("source")
    parser.add_argument("output")
    parser.add_argument("answers", nargs="?")
    args = parser.parse_args()
    rows = STEPS[args.step](args)
    write_jsonl(args.output, rows)
    print(args.step, len(rows), "rows")


if __name__ == "__main__":
    main()
