#!/usr/bin/env python3
"""Writes messages where a word was taken down as another one that sounds the same."""
import argparse
import math
import random
import re

from jsonl import read_jsonl, write_jsonl
from sound_alikes import read_names, sound_alikes, word_ranks

WORD = re.compile(r"[A-Za-z]+(?:'[a-z]+)?")
SENTENCE_BREAKS = (". ", "? ", "! ")
# Abbreviations, letters and sounds that a dictation model would not write in place of a word.
NOT_USED = set(
    "st mi se sci tv com co lb etc dr mr lt gen doc mic inc sue re na ya chi pi mu nu xi rho ho ow "
    "oh ah au na ne ni ai aye te ti la lo li fi ro bi ar er or un an ok okay a i".split()
)
# The rank of a word that is not common.
UNRANKED = 3000


def swaps_for(others, words):
    """The words to swap, each with what may take its place."""
    allowed = (words | {word for word in others if "'" in word}) - NOT_USED
    swaps = {word: sorted(others[word] & allowed) for word in others if word in allowed}
    return {word: choices for word, choices in swaps.items() if choices}


def swap(text, swaps, ranks, uses, rng):
    """The text with one or two words swapped, or None when it has none to swap."""
    places = []
    for match in WORD.finditer(text):
        starts_sentence = (
            match.start() == 0 or text[max(0, match.start() - 2) : match.start()] in SENTENCE_BREAKS
        )
        if match[0].lower() in swaps and (match[0].islower() or starts_sentence):
            places.append(match)
    if not places:
        return None
    # Words that were swapped less often go first, so the rows are not all about the commonest.
    places.sort(key=lambda match: uses.get(match[0].lower(), 0) + rng.random())
    changes = []
    for match in places[: 1 if rng.random() < 0.8 else 2]:
        word = match[0].lower()
        weights = [1 / math.sqrt(1 + ranks.get(other, UNRANKED)) for other in swaps[word]]
        other = rng.choices(swaps[word], weights)[0]
        uses[word] = uses.get(word, 0) + 1
        written = other.capitalize() if match[0][0].isupper() else other
        changes.append((match.start(), match.end(), written))
    for start, end, written in sorted(changes, reverse=True):
        text = text[:start] + written + text[end:]
    return text


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("dictionary", help="cmudict.dict of the CMU Pronouncing Dictionary")
    parser.add_argument("vocabulary", help="one word per line, the commonest first")
    parser.add_argument("names", help="lines that start with a name or another capitalized word")
    parser.add_argument("words", help="one word per line. Only these are swapped")
    parser.add_argument("sources", nargs="+", help='rows with a "clean" message')
    parser.add_argument("--output", required=True)
    parser.add_argument("--seed", type=int, required=True)
    parser.add_argument("--count", type=int, required=True, help="most rows to write")
    args = parser.parse_args()

    rng = random.Random(args.seed)
    ranks = word_ranks(args.vocabulary)
    with open(args.words, encoding="utf-8") as handle:
        words = {line.strip().lower() for line in handle}
    swaps = swaps_for(sound_alikes(args.dictionary, ranks, read_names(args.names)), words)
    messages = list(
        dict.fromkeys(
            row["clean"] for path in args.sources for row in read_jsonl(path) if row.get("clean")
        )
    )
    rng.shuffle(messages)

    uses, rows = {}, []
    for message in messages:
        message = message.replace("’", "'")
        if not 6 <= len(message.split()) <= 70 or "\n" in message:
            continue
        swapped = swap(message, swaps, ranks, uses, rng)
        if swapped:
            row_id = f"h{args.seed}-{len(rows):05d}"
            rows.append({"id": row_id, "text": swapped, "clean": message})
        if len(rows) >= args.count:
            break
    write_jsonl(args.output, rows)
    print(len(rows), "rows,", len(uses), "different words")


if __name__ == "__main__":
    main()
