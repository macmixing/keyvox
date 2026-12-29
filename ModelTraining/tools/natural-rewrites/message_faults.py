"""Why a message of the teacher, or its edited version, cannot be used."""
import re

from answer_facts import NEGATION, number_counts, swear_counts, words_in
from check_answers import names_in, sounds_near
from corrupt import FUNCTION_WORDS

LONGEST_SENTENCE = 42
CONTRACTION = re.compile(
    r"\b\w+'(?:m|re|ve|ll|d|t)\b|\b(?:it|that|there|what|he|she|who|here|where)'s\b", re.I
)
SLANG = re.compile(
    r"\b(?:gonna|wanna|gotta|kinda|sorta|lemme|gimme|ain't|y'all|dunno|'cause)\b", re.I
)
MESSAGE_FAULTS = [
    ("form", r"[—–;…*#•\[\]]|\.\.\.|[^\x00-\x7f°£€éñüíóáçèêô]", 0),
    ("filler", r"\b(?:um+|uh+|er|erm)\b", re.I),
    ("case", r"(^|[.?!] )[a-z]", 0),
    (
        "repeat",
        r"\b(the|a|an|to|of|and|is|was|in|for|my|we|he|she|it|so|but|i) \1\b",
        re.I,
    ),
    ("chatter", r"^(Sure|Here is|Here's (?:the|a) message)", 0),
    ("number form", r"\b\d+(?:st|nd|rd|th)? (?:of )?(?:hundred|dollars?|percent)\b", 0),
]


def message_fault(text):
    for reason, pattern, flags in MESSAGE_FAULTS:
        if re.search(pattern, text, flags):
            return reason
    if not re.search(r"[.?!][\"']?$", text):
        return "ending"
    if text.count('"') % 2:
        return "quotes"
    if max(len(sentence.split()) for sentence in re.split(r"[.?!]", text)) > LONGEST_SENTENCE:
        return "run-on"
    return None


def changed_facts(message, edited):
    if set(number_counts(message)) != set(number_counts(edited)):
        return "numbers"
    before, after = swear_counts(message), swear_counts(edited)
    if set(before) - set(after) or after - before:
        return "swearing"
    before, after = message.count("?"), edited.count("?")
    if abs(before - after) > (0 if before == 1 else 1):
        return "question"
    if message.count("\n\n") != edited.count("\n\n"):
        return "paragraphs"
    if bool(NEGATION.search(message)) != bool(NEGATION.search(edited)):
        return "yes/no"
    said, written = set(words_in(message)), set(words_in(edited))
    if any(not sounds_near(name, written) for name in names_in(message)):
        return "name lost"
    if any(not sounds_near(name, said) for name in names_in(edited)):
        return "name new"
    return None


def changed_voice(message, edited):
    before, after = len(CONTRACTION.findall(message)), len(CONTRACTION.findall(edited))
    if before >= 2 and after < 0.55 * before:
        return "stiff"
    said, written = set(words_in(message)), words_in(edited)
    new = [
        word
        for word in written
        if word not in said
        and word not in FUNCTION_WORDS
        and len(word) > 2
        and not sounds_near(word, said)
    ]
    if len(new) > max(2, 0.14 * len(written)):
        return "new words"
    if '"' not in edited and SLANG.search(edited):
        return "slang left"
    return None


def edit_fault(message, edited):
    fault = message_fault(edited)
    if fault:
        return fault
    share = len(words_in(edited)) / max(1, len(words_in(message)))
    if not 0.62 <= share <= 1.12:
        return "length"
    return changed_facts(message, edited) or changed_voice(message, edited)
