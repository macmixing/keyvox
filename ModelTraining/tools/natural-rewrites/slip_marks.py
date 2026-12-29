"""Reads the slips that the teacher put into a message inside [[double brackets]].

Three texts come out of one answer: what was said, what was meant, and whether the slips only hold
what a speaker would take back.
"""
import re

from answer_facts import words_in

SLIP = re.compile(r"\[\[(.*?)\]\]", re.S)
STRAIGHT = str.maketrans({"’": "'", "‘": "'", "“": '"', "”": '"', "\u202f": " ", "\u00a0": " "})
CORRECTION = re.compile(
    r"""\b(?: no,?\ wait|wait,?\ no|let\ me\ \w+(?:\ \w+)?|hold\ on|hang\ on|or\ no|hmm,?\ no
        |what\ am\ I\ saying|I\ meant\ to\ say|you\ know\ what|well|really|wait|not\ that
        |scratch\ that|or\ rather|make\ that|i\ mean|sorry|actually|no)\b""",
    re.I | re.X,
)
# Something a listener would remember: a number, a name, a small count or a time of day.
DETAIL = re.compile(
    r"\$?\d[\d:,.]*%?|\b[A-Z][a-z]{2,}\b|\b(?:two|three|four|five|six|seven|eight|nine|ten|eleven"
    r"|twelve|today|tomorrow|tonight|yesterday|morning|afternoon|noon|midnight)\b"
)
HESITATIONS = ("um", "uh", "er", "erm")
# Capitalized at the start of a sentence, so they look like names.
OPENING_WORDS = set("so and but the well".split())
PLAIN_WORDS = OPENING_WORDS | set(
    "okay hey that this then they she you can could what because not just".split()
)
SPOKEN_TOKEN = re.compile(r"\$?\w[\w$%&'@:./-]*\w%?|\$?\w%?")

# How far ahead the message has to say again what a slip took back.
WORDS_AFTER_A_SLIP = 14
MOST_NEW_WORDS = 4
MOST_NEW_CORRECTED_WORDS = 3
MOST_SWAPPED_DETAILS = 3


def tidy(text):
    """Straight quotes, single spaces, and one empty line between paragraphs."""
    text = re.sub(r"[ \t]+", " ", text.translate(STRAIGHT))
    text = re.sub(r" ?\n ?", "\n", text)
    return re.sub(r"\n{2,}", "\n\n", text).strip()


def said(marked):
    """The words as they were spoken, with the slips."""
    return tidy(SLIP.sub(lambda match: " " + match[1] + " ", marked))


def meant(marked):
    """The message without its slips, with its marks and capitals put right again."""
    text = SLIP.sub("\0", marked)
    text = re.sub(r"\s*\0\s*(?=[,.;:?!])", "", text)
    text = re.sub(r"(\S)[ ]*\0(?:[ ]*\0)*[ ]*", lambda match: match[1] + " ", text)
    text = re.sub(r"\0\s*", "", text)
    text = re.sub(r" +([,.?!])", r"\1", text)
    text = re.sub(r",,+", ",", text)
    text = re.sub(r"([.?!]),", r"\1", text)
    text = re.sub(r",([.?!])", r"\1", text)
    return tidy(
        re.sub(
            r"(^|[.?!]\"? |\n)([a-z])", lambda match: match[1] + match[2].upper(), tidy(text)
        )
    )


def gives_back(marked, message):
    """Whether taking the slips out leaves the message, word for word."""

    def key(text):
        return re.sub(r"[^a-z0-9$%]+", "", text.lower())

    return (
        "[[" in marked
        and key(SLIP.sub(" ", marked)) == key(message)
        and not re.search(r"\]\]\]|\[\[\[", marked)
    )


def only_takes_back(marked):
    """Whether every slip holds only what the message says again right after it.

    That is a wrong detail with its correction, a repeat, or a short dropped start.
    """
    for slip in SLIP.finditer(marked):
        inside = slip[1]
        after = " ".join(SLIP.sub(" ", marked[slip.end() :]).split()[:WORDS_AFTER_A_SLIP])
        said_after = set(words_in(after))
        corrections = list(CORRECTION.finditer(inside))
        if corrections:
            corrected = inside[corrections[-1].end() :]
            details = DETAIL.findall(corrected[1:] if corrected[:1].isupper() else corrected)
            if any(set(words_in(detail)) - said_after for detail in details):
                return False
            new = [word for word in words_in(corrected) if word not in said_after]
            if len(new) > MOST_NEW_CORRECTED_WORDS:
                return False
        else:
            details = [
                detail.lower()
                for detail in DETAIL.findall(inside)
                if detail.lower() not in PLAIN_WORDS
            ]
            if any(detail not in after.lower() for detail in details):
                return False
            new = [
                word
                for word in words_in(inside)
                if word not in HESITATIONS and word not in said_after
            ]
            if len(new) > MOST_NEW_WORDS:
                return False
    return True


def extra_runs(message, spoken):
    """The runs of words that were said beyond the message, or None when the message is not all there.

    The message is matched from its end, so the last version of a detail is the one that counts.
    """
    wanted = [match[0].lower() for match in SPOKEN_TOKEN.finditer(message)]
    place, matched = len(spoken) - 1, set()
    for word in reversed(wanted):
        while place >= 0 and spoken[place][0].lower() != word:
            place -= 1
        if place < 0:
            return None
        matched.add(place)
        place -= 1
    runs, run = [], []
    for i in range(len(spoken)):
        if i not in matched:
            run.append(i)
        elif run:
            runs.append(run)
            run = []
    if run or not runs or sum(map(len, runs)) > 0.6 * len(wanted) + 4:
        return None
    return runs


def is_stumble(run, spoken, text):
    """Whether a run of extra words is a repeat, a dropped start or a detail that gets corrected."""
    near = {match[0].lower() for match in spoken[run[-1] + 1 : run[-1] + 16]}
    extra = text[spoken[run[0]].start() : spoken[run[-1]].end()]
    corrections = list(CORRECTION.finditer(extra))
    if corrections:
        plain = OPENING_WORDS | {"it", "that", "i"}
        details = DETAIL.findall(extra[corrections[-1].end() :])
        most_new = None
        if len(run) > WORDS_AFTER_A_SLIP:
            return False
    else:
        plain = PLAIN_WORDS | {"it", "he", "we", "if", "is"}
        details = DETAIL.findall(extra)
        most_new = MOST_NEW_WORDS
    if any(detail.lower() not in near and detail.lower() not in plain for detail in details):
        return False
    new = [
        word
        for word in (spoken[i][0].lower() for i in run)
        if word not in near and word not in HESITATIONS
    ]
    return most_new is None or len(new) <= most_new


def adds_only_stumbles(message, text):
    """Whether the text says the whole message, and everything else in it is a stumble."""
    spoken = list(SPOKEN_TOKEN.finditer(text))
    runs = extra_runs(message, spoken)
    return runs is not None and all(is_stumble(run, spoken, text) for run in runs)


def with_new_details(message, corrected, polished):
    """The message and its Polished version with the details that the slips corrected it to.

    The teacher sometimes takes the message's own detail back and says another one. None when the
    two texts differ in more than a few details. The Polished version is dropped when a detail is
    not in it exactly once.
    """
    before, after = message.split(), corrected.split()
    if len(before) != len(after):
        return None
    changed = [
        (old, new)
        for old, new in zip(before, after)
        if old.lower().strip(",.?!") != new.lower().strip(",.?!")
    ]
    if (
        not changed
        or len(changed) > MOST_SWAPPED_DETAILS
        or not all(DETAIL.search(old) and DETAIL.search(new) for old, new in changed)
    ):
        return None
    for old, new in changed if polished else ():
        old, new = old.strip(",.?!\""), new.strip(",.?!\"")
        place = r"(?<!\w)" + re.escape(old) + r"(?!\w)"
        if len(re.findall(place, polished)) != 1:
            polished = None
            break
        polished = re.sub(place, lambda _: new, polished)
    return corrected, polished
