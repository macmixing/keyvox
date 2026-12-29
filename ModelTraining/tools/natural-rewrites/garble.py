#!/usr/bin/env python3
"""Adds misheard, missing and half-said words, which real dictation has.

The right answer keeps misheard and missing words as they were heard. It never guesses.
"""
import argparse
import collections
import random
import re

from corrupt import FUNCTION_WORDS
from jsonl import read_jsonl, write_jsonl


def whole_word(word):
    return r"(?<![\w'$.-])" + re.escape(word) + r"(?![\w'-])"


def appears_once(word, text):
    """Whether the word is in the text exactly once, in any capitalization."""
    pattern = whole_word(word)
    return len(re.findall(pattern, text, re.I)) == 1 and len(re.findall(pattern, text)) == 1


def swap_word(text, word, replacement):
    if replacement:
        return re.sub(whole_word(word), replacement, text)
    return re.sub(r" " + re.escape(word) + r"(?![\w'-])(?=[ ,.?!])", "", text)


def swappable_words(versions):
    """Words that every version of the message holds once, so they can change in all of them."""
    words = set(re.findall(r"(?<= )[a-z']{2,}(?=[ ,.?!])", versions[0]))
    return [
        word
        for word in words
        if all(
            appears_once(word, text) and re.search(r" " + re.escape(word) + r"(?=[ ,.?!])", text)
            for text in versions
        )
        and word not in ("not", "no", "never")
        and not word.endswith("n't")
    ]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source")
    parser.add_argument("output")
    parser.add_argument("seed", type=int)
    parser.add_argument("share", type=float, help="share of rows with a misheard or missing word")
    args = parser.parse_args()

    rng = random.Random(args.seed)
    rows = read_jsonl(args.source)
    counts = collections.Counter(
        word for row in rows for word in re.findall(r"(?<![\w'])[a-z]{3,}(?![\w'])", row["casual"])
    )
    vocabulary = [word for word, count in counts.items() if count >= 5]
    stats = collections.Counter()

    for row in rows:
        versions = [row["text"], row["casual"]]
        if row.get("polished"):
            versions.append(row["polished"])

        if rng.random() < args.share and "\n1. " not in row["casual"]:
            for _ in range(rng.choice([1, 1, 2, 3])):
                candidates = swappable_words(versions)
                if not candidates:
                    break
                word = rng.choice(sorted(candidates))
                if rng.random() < 0.45:
                    replacement = ""
                elif word in FUNCTION_WORDS:
                    replacement = rng.choice(sorted(FUNCTION_WORDS - {"no", "not"}))
                else:
                    replacement = rng.choice(vocabulary)
                versions = [swap_word(text, word, replacement) for text in versions]
                stats["misheard" if replacement else "missing"] += 1

        if rng.random() < args.share * 0.6:
            words = versions[0].split(" ")
            for _ in range(rng.choice([1, 1, 2])):
                i = rng.randrange(len(words))
                word = words[i]
                if re.match(r"^[a-z]{3,}[,.?!]?$", word):
                    words[i] = word[: rng.choice([1, 1, 1, 2, 3])] + " " + word
                    stats["half word"] += 1
            versions[0] = " ".join(words)

        row["text"], row["casual"] = versions[:2]
        if row.get("polished"):
            row["polished"] = versions[2]

    write_jsonl(args.output, rows)
    print(len(rows), dict(stats))


if __name__ == "__main__":
    main()
