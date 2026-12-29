"""Finds words that no training message may hold."""
import re
import unicodedata

PLAIN_WORD = r"[^\W\d_]+(?:['’-][^\W\d_]+)*"

# Matches a blocked word's letters. None until load is called.
_blocked = None


def letter_form(word):
    """The letters of a word, with case and accents folded."""
    decomposed = unicodedata.normalize("NFD", word.casefold())
    return "".join(char for char in decomposed if unicodedata.category(char)[0] == "L")


def load(path):
    """Reads plain words or regular expressions, one per line.

    An expression has to match all of a word's letters, with case and accents folded.
    """
    global _blocked
    with open(path, encoding="utf-8") as handle:
        lines = [unicodedata.normalize("NFC", line.strip()) for line in handle]
    patterns = [
        letter_form(line) if re.fullmatch(PLAIN_WORD, line) else f"(?:{line})"
        for line in lines
        if line
    ]
    _blocked = re.compile("|".join(patterns), re.I) if patterns else None


def holds_blocked_word(text):
    if _blocked is None:
        return False
    # A word joined by a hyphen or a slash is read whole and in parts.
    words = set(text.split()) | set(re.split(r"[^\w'’\u0300-\u036f]+|_", text))
    return any(_blocked.fullmatch(letter_form(word)) for word in words)
