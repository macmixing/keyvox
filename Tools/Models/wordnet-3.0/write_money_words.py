#!/usr/bin/env python3
"""Writes the words about money that KeyVoxStyleRewrite reads as signs that a number near them is a price.

WordNet files everything anyone can have or give under possession, so only the parts of it that are money count:
what is spent, sums, debts, credit, funds, financial aid, and money itself. Verbs count when their definition says
that something is paid, costs something, or is done for money. A word is listed under a part of speech when a sense
like that is one it is really used in, and then also as the noun or verb WordNet derives from that sense.

Usage: write_money_words.py <extracted WordNet-3.0 folder> <output file>
The folder is the official archive pinned in sources.lock.json, unpacked.
"""

import collections
import pathlib
import re
import sys

# The numbers of WordNet's files.
POSSESSION, COMMUNICATION = 21, 10
VERBS_OF_POSSESSION, VERBS_OF_STATE, VERBS_OF_SOCIETY = 40, 42, 41
MEASURES = {3, 7, 23, 24, 28}

# Everything WordNet files below these is money. The first sense of the word under possession is meant.
MONEY_NOUNS = ["expenditure", "sum", "liabilities", "credit", "funds", "money", "financial_loss", "medium_of_exchange", "aid"]
# Papers such as invoices are filed under communication.
PAYMENT_PAPER = re.compile(r"\b(owed|payments?)\b")
PAYING = re.compile(r"\b(money|monetary|prices?|priced|costs?|payments?|pays?|paid|paying|financially|purchase|bank|bills?|owed|debts?|salary|wages?)\b")
FOR_MONEY = re.compile(r"\bfor money\b")
WORTH = re.compile(r"\b(money|monetary|prices?|priced|costs?|payments?|pays?|paid|paying|currency|financial|financially|bills?|owed|debts?)\b")

# The money senses are more than this share of all uses, or a smaller share when one is among the first senses.
MAIN_SHARE = 0.25
SMALLEST_SHARE = 0.12
FIRST_SENSES = 3

Sense = collections.namedtuple("Sense", "file words above derived definition")


def read(folder):
    senses, words, uses = {}, {}, collections.Counter()
    for pos, name in (("n", "noun"), ("v", "verb")):
        for line in (folder / f"data.{name}").open(encoding="latin-1"):
            if line.startswith(" "):
                continue
            fields, gloss = line.split(" | ", 1)
            fields = fields.split()
            start = 5 + 2 * int(fields[3], 16)
            links = [fields[start + 4 * i:start + 4 * i + 4] for i in range(int(fields[start - 1]))]
            senses[pos, fields[0]] = Sense(
                int(fields[1]),
                [word.lower() for word in fields[4:start - 1:2]],
                [(link[2], link[1]) for link in links if link[0] in ("@", "@i")],
                [(link[2], link[1]) for link in links if link[0] == "+"],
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


def money_senses(senses, words):
    roots = {next(sense for sense in words[word, "n"] if senses[sense].file == POSSESSION) for word in MONEY_NOUNS}

    def is_below_root(sense):
        found, waiting = {sense}, [sense]
        while waiting:
            above = set(senses[waiting.pop()].above) - found
            found |= above
            waiting += above
        return bool(found & roots)

    def is_money(key, sense):
        if key[0] == "n":
            return sense.file == POSSESSION and is_below_root(key) \
                or sense.file == COMMUNICATION and PAYMENT_PAPER.search(sense.definition)
        return sense.file in (VERBS_OF_POSSESSION, VERBS_OF_STATE) and PAYING.search(sense.definition) \
            or sense.file == VERBS_OF_SOCIETY and FOR_MONEY.search(sense.definition)

    return {key for key, sense in senses.items() if is_money(key, sense)}


def main(folder, output):
    senses, words, uses = read(folder / "dict")
    money = money_senses(senses, words)

    def share(word, parts):
        """How much of the word's use is about money. Every sense counts once more than it occurs in WordNet's texts."""
        every = [sense for pos in parts for sense in words.get((word, pos), [])]
        return sum(uses[word, sense] + 1 for sense in every if sense in money) / sum(uses[word, sense] + 1 for sense in every)

    def is_measure(word, pos):
        """Whether the word also names something that is said in numbers, such as a rate."""
        most = max((uses[word, sense] for sense in words[word, pos] if sense in money), default=0)
        return pos == "n" and any(
            senses[sense].file in MEASURES and sense not in money and not WORTH.search(senses[sense].definition)
            and 2 * uses[word, sense] > most
            for sense in words[word, pos]
        )

    def is_listed(word, pos):
        own = share(word, pos)
        if not word.isalpha() or own == 0 or is_measure(word, pos):
            return False
        both = share(word, "nv")
        is_counted = any(uses[word, sense] for sense in words[word, pos])
        has_money_first = any(sense in money and (uses[word, sense] or not is_counted) for sense in words[word, pos][:FIRST_SENSES])
        return min(own, both) > MAIN_SHARE or has_money_first and both >= SMALLEST_SHARE

    listed = {key for key in words if is_listed(*key)}

    def is_derived(word, pos):
        """Whether the word is listed under the other part of speech for a sense that this one comes from."""
        return (word, "v" if pos == "n" else "n") in listed and not is_measure(word, pos) and any(
            linked in money and linked[0] != pos and word in senses[linked].words
            for sense in words[word, pos][:FIRST_SENSES] for linked in senses[sense].derived
        )

    listed |= {key for key in words if is_derived(*key)}
    names = {"n": "noun", "v": "verb"}
    output.write_text("".join(f"{word} {names[pos]}\n" for word, pos in sorted(listed)), encoding="utf-8")


if __name__ == "__main__":
    main(pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]))
