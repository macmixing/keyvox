#!/usr/bin/env python3
"""Writes the words about paying, owning, and worth that KeyVoxStyleRewrite reads as signs of money.

A word is listed under each part of speech WordNet files under possession, as long as that is one of its main
senses. Verbs of possession also cover having and holding anything at all, so a verb needs a tie to money too.

Usage: write_money_words.py <extracted WordNet-3.0 folder> <output file>
The folder is the official archive pinned in sources.lock.json, unpacked.
"""

import collections
import pathlib
import re
import sys

POSSESSION = {"n": 21, "v": 40}
# Later senses are not what a word usually means.
MAIN_SENSES = 2
# A verb that names money in its definition is still about money in the sense after those.
MONEY_VERB_SENSES = 3
# Words with more senses than this are used for nearly everything.
MOST_SENSES = 15
MONEY = re.compile(r"\b(money|moneys|monetary|prices?|priced|costs?|payments?|pays?|paid|paying|currency|financial|financially|bills?|owed)\b")

Sense = collections.namedtuple("Sense", "file words links definition")


def read(folder):
    senses, words, uses = {}, {}, collections.Counter()
    for pos, name in (("n", "noun"), ("v", "verb")):
        for line in (folder / f"data.{name}").open(encoding="latin-1"):
            if line.startswith(" "):
                continue
            fields, gloss = line.split(" | ", 1)
            fields = fields.split()
            count = int(fields[3], 16)
            start = 5 + 2 * count
            links = [fields[start + 4 * i:start + 4 * i + 4] for i in range(int(fields[start - 1]))]
            senses[pos, fields[0]] = Sense(
                int(fields[1]),
                [word.lower() for word in fields[4:4 + 2 * count:2]],
                [((link[2], link[1]), int(link[3][:2], 16), int(link[3][2:], 16)) for link in links if link[0] == "+"],
                re.sub(r'"[^"]*"', "", gloss),
            )
        for line in (folder / f"index.{name}").open(encoding="latin-1"):
            if not line.startswith(" "):
                fields = line.split()
                words[fields[0], pos] = [(pos, offset) for offset in fields[-int(fields[2]):]]
    for line in (folder / "index.sense").open(encoding="latin-1"):
        key, offset, _, count = line.split()
        word, details = key.split("%")
        if details[0] in "12":
            uses[word, ("n" if details[0] == "1" else "v", offset)] = int(count)
    return senses, words, uses


def main(folder, output):
    senses, words, uses = read(folder / "dict")

    def is_used(word, sense):
        """Whether the sense occurs in WordNet's texts, or no other sense of the word does either."""
        return uses[word, sense] > 0 or not any(uses[word, other] for other in words[word, sense[0]])

    def main_senses(word, pos):
        every = words[word, pos]
        if not word.isalpha() or len(every) > MOST_SENSES:
            return []
        return [sense for sense in every[:MAIN_SENSES] if is_used(word, sense)]

    def is_about_money(sense):
        return any(senses[linked].file == POSSESSION["n"] for linked, _, _ in senses[sense].links if linked in senses) \
            or MONEY.search(senses[sense].definition)

    def is_mostly_possession(word, pos):
        """Whether the word is used for possession at least as often as for anything else in WordNet's texts."""
        every = words[word, pos]
        possession = sum(uses[word, sense] for sense in every if senses[sense].file == POSSESSION[pos])
        return possession * 2 >= sum(uses[word, sense] for sense in every)

    def derives(word, sense, sources):
        """Whether WordNet derives this sense of the word from the same word in the other part of speech."""
        return any(own in (0, senses[sense].words.index(word) + 1) and (word, linked) in sources
                   for linked, own, _ in senses[sense].links)

    listed, other_verbs = set(), set()
    for word, pos in words:
        for sense in main_senses(word, pos):
            if senses[sense].file != POSSESSION[pos]:
                continue
            if pos == "v" and is_about_money(sense) or pos == "n" and is_mostly_possession(word, pos):
                listed.add((word, sense))
            elif pos == "v" and is_mostly_possession(word, pos) and any(uses[word, every] for every in words[word, pos]):
                other_verbs.add((word, sense))

        if pos == "v" and word.isalpha():
            listed.update((word, sense) for sense in words[word, pos][:MONEY_VERB_SENSES]
                          if senses[sense].file == POSSESSION[pos] and MONEY.search(senses[sense].definition)
                          and is_used(word, sense))

    kept = {(word, sense[0]) for word, sense in listed}
    for word, pos in words:
        main = main_senses(word, pos)
        if main and any(derives(word, sense, listed) for sense in words[word, pos]):
            kept.add((word, pos))
        elif main and derives(word, main[0], other_verbs):
            kept.update({(word, "n"), (word, "v")})

    names = {"n": "noun", "v": "verb"}
    output.write_text("".join(f"{word} {names[pos]}\n" for word, pos in sorted(kept)), encoding="utf-8")


if __name__ == "__main__":
    main(pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]))
