"""Gives a Polished answer back the small words that show how the speaker feels.

An editor sometimes cuts them as if they were fillers.
"""
import difflib
import re

FEELING_WORDS = set(
    "honestly literally seriously really totally definitely absolutely frankly sadly luckily "
    "thankfully hopefully unfortunately".split()
)
# A word or a mark, with the space in front of it.
TOKEN = re.compile(r"\s*(?:[\w'’@%$&/:.+-]*\w|[^\w\s])")
OPENING = re.compile(r"\b(" + "|".join(sorted(FEELING_WORDS)) + r"),(\s*)([A-Za-z'’]+)", re.I)


def with_feelings(message, polished):
    """The Polished text, with the feeling words that were cut from the message."""
    before, after = TOKEN.findall(message), TOKEN.findall(polished)
    keys = [[token.strip().lower() for token in tokens] for tokens in (before, after)]
    kept, restored, follows = [], False, False
    for change, start, end, new_start, new_end in difflib.SequenceMatcher(
        None, *keys, autojunk=False
    ).get_opcodes():
        cut = [token for token in keys[0][start:end] if re.search(r"\w", token)]
        if change == "delete" and cut and FEELING_WORDS.issuperset(cut):
            kept += before[start:end]
            restored = follows = True
            continue
        tokens = after[new_start:new_end]
        if follows and change == "equal":
            # The word after a feeling word is no longer the first one, so it is written as said.
            tokens[0] = before[start]
        kept += tokens
        follows = False
    text = "".join(kept)
    if not restored:
        return text

    def as_it_was_said(match):
        """The word after an opening feeling word lost its place at the start of the sentence."""
        said = re.search(
            r"\b" + match[1] + r",\s*(" + re.escape(match[3]) + ")", message, re.I
        )
        return match[1] + ", " + (said[1] if said else match[3])

    return OPENING.sub(as_it_was_said, text)
