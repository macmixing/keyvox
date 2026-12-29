"""Common words that sound the same but are written differently, by the CMU Pronouncing Dictionary.

Names and spelling variants of one word are left out.
"""
import collections
import re

MOST_COMMON = 16000
SPELLING_VARIANTS = [
    (r"ph", "f"),
    (r"re$", "er"),
    (r"(?<=\w\w)our", "or"),
    (r"que$", "k"),
    (r"ogue$", "og"),
    (r"ae|oe", "e"),
    (r"ey", "ay"),
    (r"ise|yze|yse", "ize"),
    (r"ie$", "y"),
    (r"(.)\1", r"\1"),
]
# The words whose contractions are used, such as "they're".
CONTRACTED = set("i you he she it we they who that there here where what how let".split())


def plain_spelling(word):
    for pattern, replacement in SPELLING_VARIANTS:
        word = re.sub(pattern, replacement, word)
    return word


def word_ranks(vocabulary):
    """The place of every common word in a file with one word per line, the commonest first."""
    with open(vocabulary, encoding="utf-8") as handle:
        return {line.strip(): i for i, line in enumerate(handle) if i < MOST_COMMON}


def read_names(path):
    with open(path, encoding="utf-8") as handle:
        return {line.split()[0].lower() for line in handle if line.strip()}


def usable(word, ranks, names):
    if len(word) < 2 or word in names or not re.fullmatch(r"[a-z]+('[a-z]+)?", word):
        return False
    if word in ranks:
        return True
    base = word.split("'")[0]
    return bool(re.search(r"'(re|s|ve|ll|d)$", word) and base in ranks and base in CONTRACTED)


def sound_alikes(dictionary, ranks, names):
    """For every word, the other words with the same sounds."""
    by_sound = collections.defaultdict(set)
    with open(dictionary, encoding="utf-8") as handle:
        for line in handle:
            parts = line.split("#")[0].split()
            if len(parts) < 2:
                continue
            word = re.sub(r"\(\d\)$", "", parts[0])
            if usable(word, ranks, names):
                by_sound[re.sub(r"\d", "", "-".join(parts[1:]))].add(word)
    others = collections.defaultdict(set)
    for words in by_sound.values():
        for word in words:
            others[word] |= {
                other for other in words if plain_spelling(other) != plain_spelling(word)
            }
    return others
