"""Defects that keep a row out of a training set."""
import re

from answer_facts import DOLLARS, swear_counts

REAL_DOMAIN = re.compile(
    r"\b(?:gmail|yahoo|hotmail|outlook|icloud|aol|proton(?:mail)?|google|amazon|apple|facebook"
    r"|linkedin|github)\.(?:com|org|net|me)\b",
    re.I,
)
AMOUNT_AND_COMMA = re.compile("(" + DOLLARS + "), ")
# Spoken forms that Polished writes out.
COLLOQUIAL = re.compile(
    r"\b(?:gonna|gotta|wanna|kinda|lemme|gimme|ain't|dunno|hafta|'cause|sorta|outta)\b", re.I
)
ABOUT_ITS_RULES = re.compile(
    r"(?:\bI (?:cannot|can't|can not|won't|am unable to|can,? however,?)\b[^.!?]{0,40}"
    r"\b(?:write|generate|create|fulfill|produce|provide)\b[^.!?]{0,80}"
    r"\b(?:message|text|content|language|swear|profan|curse|fact)"
    r"|swear words|abusive language|profanity|curse words|\blanguage model\b|\bas an AI\b"
    r"|safety guidelines|the (?:requested|specified) (?:word|format|pattern)"
    r"|starting with a or an)",
    re.I,
)


def defect(dictated, answer):
    """Why the answer teaches something wrong, or None."""
    if REAL_DOMAIN.search(dictated + " " + answer):
        return "real address"
    if any(
        amount[1] + " " in answer and amount[1] + ", " not in answer
        for amount in AMOUNT_AND_COMMA.finditer(dictated)
    ):
        return "eaten comma"
    said, kept = swear_counts(dictated), swear_counts(answer)
    if said - kept and len(said) > len(kept):
        return "lost swearing"
    return None


def talks_about_its_rules(text):
    """Whether the teacher wrote about its own rules instead of writing a message."""
    return bool(ABOUT_ITS_RULES.search(text))
