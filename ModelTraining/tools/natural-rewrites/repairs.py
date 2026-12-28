"""Speaker self-repairs added by code.

The dropped words always come first and the finished words always come last.
Every random draw is kept in a fixed order, so a seed always repairs a text the same way.
"""
import re
from collections import Counter

DAYS = "Monday Tuesday Wednesday Thursday Friday Saturday Sunday".split()
MONTHS = (
    "January February March April June July August September October November December"
).split()
SMALL_NUMBERS = "two three four five six seven eight nine".split()
MARKERS = [
    "no wait", "no wait", "no", "sorry", "I mean", "I mean", "actually", "scratch that",
    "or rather", "make that", "wait no", "no sorry", "er no", "wait", "no I mean", "uh no",
]
# A sentence that stops after one of these words sounds unfinished.
HANGING_WORDS = set(
    "the a an my your was were is are am be been to of for with that and because if should could "
    "would can will have has had do did going gonna need want think just really".split()
)
# Words a speaker says again when correcting what follows them.
LEAD_WORDS = set(
    "on at to for by with from in the my your our a until till before after around about".split()
)
RESTART_JOINS = [", ", ", ", " ", ", uh, ", " um "]

# Taken from the source texts by init.
NAMES, NOUNS, OPENINGS = [], [], []
_names, _nouns = set(), set()


def init(texts, common_words, unusable=None):
    """Collects names, nouns and unfinished openings from the source texts.

    Nouns that the unusable expression matches are never the wrong word a speaker takes back.
    """
    names, openings, nouns = Counter(), Counter(), Counter()
    for text in texts:
        for sentence in re.split(r"(?<=[.!?])\s+", text):
            words = sentence.split(" ")
            for previous, word in zip(words, words[1:]):
                name = re.match(r"^([A-Z][a-z]{2,})[,.?!]?$", word)
                if (
                    name
                    and not re.search(r"[.!?:]$", previous)
                    and name[1].lower() not in common_words
                    and name[1] not in DAYS + MONTHS
                ):
                    names[name[1]] += 1
                noun = re.match(r"^([a-z]{3,})[,.?!]?$", word)
                if noun and previous.lower() in ("the", "my", "your", "a", "our"):
                    nouns[noun[1]] += 1
            hanging = [i for i in (1, 2, 3) if len(words) > 6 and words[i].lower() in HANGING_WORDS]
            if (
                hanging
                and re.match(r"^(I|We|You|They|He|She|It|Can|Could|Do|If|The|My)\b", sentence)
                and all(re.match(r"^[A-Za-z']+$", word) for word in words[:4])
            ):
                openings[" ".join(words[: 1 + hanging[0]])] += 1
    NAMES.extend(names)
    NOUNS.extend(
        noun
        for noun, count in nouns.items()
        if count >= 2 and not (unusable and unusable.fullmatch(noun))
    )
    OPENINGS.extend(openings)
    _names.update(NAMES)
    _nouns.update(NOUNS)


def correction_marker(rng):
    marker = rng.choice(MARKERS)
    draw = rng.random()
    if draw < 0.45:
        return ", " + marker + ", "
    if draw < 0.65:
        return ", " + marker + " "
    if draw < 0.9:
        return " " + marker + " "
    return ". " + marker[0].upper() + marker[1:] + ", "


def wrong_detail(word, rng):
    """Another day, month, count, time, amount or name to say by mistake, or None."""
    for choices in (DAYS, MONTHS, SMALL_NUMBERS):
        if word in choices:
            return rng.choice([other for other in choices if other != word])
    time = re.match(r"^(\d{1,2}):(\d\d)$", word)
    if time:
        hour = (int(time[1]) + rng.choice([1, 2, 10, 11]) - 1) % 12 + 1
        return f"{hour}:{rng.choice([time[2], '00', '15', '30', '45'])}"
    number = re.match(r"^(\$?)(\d{2,4})(%?)$", word)
    if number and not 1900 < int(number[2]) < 2100:
        scaled = int(int(number[2]) * rng.choice([0.5, 0.8, 1.2, 2]))
        return number[1] + str(max(2, scaled + rng.choice([0, 1, 5]))) + number[3]
    if word in _names:
        return rng.choice(NAMES)
    return None


def self_correction(text, rng):
    """Says a wrong detail, a marker, and then the right one."""
    words = text.split(" ")
    candidates = []  # (position, wrong word, how often it is picked)
    for i, word in enumerate(words):
        body = re.sub(r"[.,!?]+$", "", word)
        wrong = wrong_detail(body, rng)
        if wrong and wrong != body:
            candidates.append((i, wrong, 3))
        elif (
            i
            and body.isalpha()
            and body.islower()
            and body in _nouns
            and words[i - 1].lower() in ("the", "my", "your", "a", "our")
        ):
            candidates.append((i, rng.choice(NOUNS), 1))
    if not candidates:
        return None
    i, wrong, _ = rng.choices(candidates, [weight for _, _, weight in candidates])[0]
    marker = correction_marker(rng)
    back = 0
    while (
        back < rng.choice([0, 0, 1, 2])
        and i - back - 1 >= 0
        and words[i - back - 1].lower() in LEAD_WORDS
    ):
        back += 1
    said_again = " ".join(words[i - back : i] + [words[i]])
    return " ".join(words[:i] + [wrong + marker + said_again] + words[i + 1 :])


def lowercase_start(text):
    first = text.split(" ")[0]
    if (
        first == "I"
        or first.startswith("I'")
        or first in _names
        or first in DAYS + MONTHS
        or not first[:1].isalpha()
        or not first[1:].islower()
    ):
        return text
    return text[0].lower() + text[1:]


def false_start(text, rng):
    """An opening that is dropped, or the speaker's own opening said twice."""
    words = text.split(" ")
    if rng.random() < 0.4 and OPENINGS:
        opening = rng.choice(OPENINGS)
        joins = [
            ", well, ", ", no, ", ", I mean, ", ", uh, ", ", wait, ", ", um, ", ", actually, ",
            " uh ",
        ]
        return opening + rng.choice(joins) + lowercase_start(text)
    start = words[: rng.randint(1, min(4, len(words) - 1))]
    if any(re.search(r"[.!?:]$", word) for word in start):
        return None
    return " ".join(start) + rng.choice(RESTART_JOINS) + lowercase_start(text)


def restart(text, rng):
    """Backs up two to four words in the middle and says them again."""
    words = text.split(" ")
    if len(words) < 7:
        return None
    i = rng.randint(2, len(words) - 4)
    phrase = words[i : i + rng.randint(2, 4)]
    if any(not re.match(r"^[A-Za-z']+$", word) for word in phrase):
        return None
    if len(phrase[-1]) > 4:
        rng.random()  # Unused, but it keeps later draws in the same order.
    return " ".join(words[:i] + phrase) + rng.choice(RESTART_JOINS) + " ".join(words[i:])


def repair(text, rng):
    """Adds one self-repair, sometimes two in longer texts. None when it does not fit."""
    if "\n" in text:
        return None
    kind = rng.choices([self_correction, false_start, restart], [5, 3, 2])[0]
    repaired = kind(text, rng)
    if repaired and rng.random() < 0.2 and len(text.split()) > 15:
        repaired = restart(repaired, rng) or repaired
    return repaired
