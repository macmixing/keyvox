#!/usr/bin/env python3
"""Writes the words about money that KeyVoxStyleRewrite reads as signs that a number near them is a price.

WordNet files everything anyone can have or give under possession, so only the parts of it that are money count:
what is spent, sums, debts, credit, funds, financial aid, and money itself. Any other word counts when its definition
says that it is money, that something is paid, sold, or owed, or what it is worth or costs. A word is listed under a part of speech when a
sense like that is one it is really used in, and then also as the noun or verb WordNet derives from that sense.

A line is a word and its part of speech, or the word alone when WordNet knows it as only one.

Usage: write_money_words.py <extracted WordNet-3.0 folder> <output file>
The folder is the official archive pinned in sources.lock.json, unpacked.
"""

import collections
import pathlib
import re
import sys

NAMES = {"n": "noun", "v": "verb", "a": "adj", "r": "adv"}
ROLES = {"n": "noun", "v": "verb", "a": "adjective"}
# The digits that stand for a part of speech in the keys of senses. Some adjectives have one of their own.
KEY_DIGITS = {"1": "n", "2": "v", "3": "a", "4": "r", "5": "a"}

# The numbers of WordNet's files.
ACTS, ATTRIBUTES, JUDGMENTS, COMMUNICATION, POSSESSION = 4, 7, 9, 10, 21
VERBS_OF_THOUGHT, VERBS_OF_SPEECH, VERBS_OF_POSSESSION, VERBS_OF_SOCIETY, VERBS_OF_STATE = 31, 32, 40, 41, 42
MEASURES = {3, 7, 23, 24, 28}

# Everything WordNet files below these is money. The first sense of the word under possession is meant.
MONEY_NOUNS = ["expenditure", "sum", "liabilities", "credit", "funds", "money", "financial_loss", "medium_of_exchange", "aid"]


def words(pattern):
    return re.compile(rf"\b(?:{pattern})\b")


# What the definition of a noun or an adjective about money says, by the file it is in.
NOUN_DEFINITIONS = {
    # What only takes the form of money is wealth of any kind.
    POSSESSION: words("(?<!form of )money|wages|reimbursement|repayment of a loan|credit and debit|accounting entry"),
    COMMUNICATION: words("owed|payments?|value of something|likely cost|market price"),
    ATTRIBUTES: words("salary"),
}
ADJECTIVE_DEFINITION = words("prices?|cost|costing|specified value|monetary value")
# The same for verbs.
PAYING = words(
    "money|monetary|investment|prices?|priced|costs?|payments?|pays?|paid|paying|financially|purchase|bank|bills?|owed|debts?"
    "|salary|wages?|gratuity|charity|credits and debits"
)
VERB_DEFINITIONS = {
    VERBS_OF_POSSESSION: PAYING,
    VERBS_OF_STATE: PAYING,
    VERBS_OF_SOCIETY: words("for money"),
    VERBS_OF_THOUGHT: words("(?:determine|assign).*value (?:of|to)"),
    VERBS_OF_SPEECH: words("(?:the|a|market) price"),
}
# What selling is, so the kinds of it are found below it.
SELLING = words("exchange.*for.*money")
# A judgment of worth can be about anything, so it only counts for a word that is also about money otherwise.
JUDGED_WORTH = words(r"worth(?! \w+ing)|value of something")
WORTH = words("money|monetary|prices?|priced|costs?|payments?|pays?|paid|paying|currency|financial|financially|bills?|owed|debts?")
ASKED_PRICE = words("fee|charged?|price")
QUANTITY = words("quantity|quantities")

# The money senses are more than this share of all uses, or a smaller share when one is among the first senses.
MAIN_SHARE = 0.25
SMALLEST_SHARE = 0.12
FIRST_SENSES = 3
# WordNet puts the senses that matter most first, so a price among this many counts even when its texts lack it.
LEADING_SENSES = 2

Sense = collections.namedtuple("Sense", "file words above derived definition written")


def read(folder):
    senses, entries, uses = {}, {}, collections.Counter()
    for pos, name in NAMES.items():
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
                fields[4:start - 1:2],
            )
        for line in (folder / f"index.{name}").open(encoding="latin-1"):
            if not line.startswith(" "):
                fields = line.split()
                entries[fields[0], pos] = [(pos, offset) for offset in fields[-int(fields[2]):]]
    for line in (folder / "index.sense").open(encoding="latin-1"):
        key, offset, _, count = line.split()
        word, details = key.split("%")
        uses[word, (KEY_DIGITS[details[0]], offset)] = int(count)
    return senses, entries, uses


def money_senses(senses, entries):
    roots = {next(sense for sense in entries[word, "n"] if senses[sense].file == POSSESSION) for word in MONEY_NOUNS}

    def is_below_root(sense):
        found, waiting = {sense}, [sense]
        while waiting:
            above = set(senses[waiting.pop()].above) - found
            found |= above
            waiting += above
        return bool(found & roots)

    def is_money(key, sense):
        pos = key[0]
        if pos == "a":
            return ADJECTIVE_DEFINITION.search(sense.definition)
        definition = {"n": NOUN_DEFINITIONS, "v": VERB_DEFINITIONS}.get(pos, {}).get(sense.file)
        # What the definition of a noun adds after its first part only explains more.
        main = sense.definition.split(";")[0] if pos == "n" else sense.definition
        if definition and definition.search(main):
            return True
        return pos == "n" and (
            sense.file == POSSESSION and is_below_root(key)
            or sense.file == ACTS and any(SELLING.search(senses[above].definition) for above in sense.above)
        )

    return {key for key, sense in senses.items() if is_money(key, sense)}


def main(folder, output):
    senses, entries, uses = read(folder / "dict")
    money = money_senses(senses, entries)

    def about_money(word, pos):
        """The senses of a word that are about money."""
        found = {sense for sense in entries.get((word, pos), []) if sense in money}
        judged = {
            sense for sense in entries.get((word, pos), [])
            if found and pos == "n" and senses[sense].file == JUDGMENTS and JUDGED_WORTH.search(senses[sense].definition)
        }
        return found | judged

    def share(word, parts):
        """How much of the word's use is about money. Every sense counts once more than it occurs in WordNet's texts."""
        every = [sense for pos in parts for sense in entries.get((word, pos), [])]
        found = set().union(*(about_money(word, pos) for pos in parts))
        return sum(uses[word, sense] + 1 for sense in every if sense in found) / sum(uses[word, sense] + 1 for sense in every)

    def is_measure(word, pos):
        """Whether the word also names something that is said in numbers, such as a rate."""
        found = about_money(word, pos)
        most = max((uses[word, sense] for sense in found), default=0)
        return pos == "n" and any(
            senses[sense].file in MEASURES and sense not in found and not WORTH.search(senses[sense].definition)
            and 2 * uses[word, sense] > most
            for sense in entries[word, pos]
        )

    def is_listed(word, pos):
        """Whether money is what the word means in all its parts of speech, so telling them apart does not matter."""
        found = about_money(word, pos)
        if not found or is_measure(word, pos):
            return False
        both = share(word, pos if pos == "a" else "nv")
        is_counted = any(uses[word, sense] for sense in entries[word, pos])
        has_money_first = any(sense in found and (uses[word, sense] or not is_counted) for sense in entries[word, pos][:FIRST_SENSES])
        return min(share(word, pos), both) > MAIN_SHARE or has_money_first and both >= SMALLEST_SHARE

    def is_listed_alone(word, pos):
        """Whether money is what the word means in this part of speech."""
        return about_money(word, pos) and not is_measure(word, pos) and (
            share(word, pos) > MAIN_SHARE or pos != "a" and any(
                sense in money and ASKED_PRICE.search(senses[sense].definition) for sense in entries[word, pos][:LEADING_SENSES]
            )
        )

    single = [key for key in entries if key[0].isalpha() and key[1] in ROLES]
    listed = {key for key in single if is_listed(*key)}

    def is_derived(word, pos):
        """Whether the word is listed under the other part of speech for a sense that this one comes from."""
        return pos != "a" and (word, "v" if pos == "n" else "n") in listed and not is_measure(word, pos) and any(
            linked in money and linked[0] != pos and word in senses[linked].words
            for sense in entries[word, pos][:FIRST_SENSES] if not QUANTITY.search(senses[sense].definition)
            for linked in senses[sense].derived
        )

    listed |= {key for key in single if is_derived(*key) or is_listed_alone(*key)}

    def line(word, pos):
        return word if sum((word, other) in entries for other in NAMES) == 1 else f"{word} {ROLES[pos]}"

    output.write_text("".join(sorted(line(*key) + "\n" for key in listed)), encoding="utf-8")


if __name__ == "__main__":
    main(pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]))
