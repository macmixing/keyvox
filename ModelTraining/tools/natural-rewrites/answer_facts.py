"""The details of a text that an answer has to keep: numbers, swearing and yes or no."""
import re
from collections import Counter

from hear import tokenize

# A whole amount, and one that ends in cents or on the dollar.
DOLLARS = r"\$\d(?:[\d,]*\d)?(?:\.\d+)?"
DOLLARS_AND_CENTS = r"\$\d(?:[\d,]*\d)?(?:\.\d\d)?"
NEGATION = re.compile(
    r"\b(?:not|never|no|nobody|nothing|none|nowhere|cannot|without|ain't|\w+n't)\b", re.I
)
SWEARING = re.compile(
    r"\b(?:\w*fuck\w*|\w*shit\w*|damn\w*|goddamn\w*|hell|ass(?:es|hole\w*)?|bitch\w*|crap\w*"
    r"|bastard\w*|pissed)\b",
    re.I,
)


def words_in(text):
    return re.findall(r"[a-z0-9']+", text.lower().replace("’", "'"))


def number_counts(text):
    """Every number as its digits, however it was written."""
    return Counter(token.word for token in tokenize(text) if token.word[0] == "#")


def swear_counts(text):
    return Counter(word.lower() for word in SWEARING.findall(text))
