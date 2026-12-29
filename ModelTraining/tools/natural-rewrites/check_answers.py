#!/usr/bin/env python3
"""Keeps a finished answer only when its facts are the ones that were dictated."""
import argparse
import difflib
import json
import re
from collections import Counter

from answer_facts import NEGATION, number_counts, swear_counts, words_in
from corrupt import FUNCTION_WORDS
from jsonl import read_jsonl

ODD_FORM = re.compile(
    r"[—–;…*#•]|\.\.\.|DICTATION|INTENT|[^\x00-\x7f°é£€ñü’‘“”]"
)
# Words that Polished may write although nobody said them.
POLISHED_WORDS = {"said", "told", "says", "asked", "because", "going", "want"}
STRAIGHT_QUOTES = str.maketrans("’‘“”", "''\"\"")


def sounds_near(word, others):
    """Whether a word is one of the others, or close enough to be a misheard one."""
    return word in others or any(
        abs(len(word) - len(other)) < 4
        and difflib.SequenceMatcher(None, word, other).ratio() >= 0.6
        for other in others
        if other[:1] == word[:1] or len(word) > 4
    )


def names_in(text):
    """Words with a capital inside a sentence."""
    return {match[1].lower() for match in re.finditer(r"(?<=[a-z,] )([A-Z][a-z]{2,})\b", text)}


def wrong_length(style, dictated, clean, answer):
    if len(answer) > len(dictated) * 1.1 + 3:
        return "longer"
    if len(answer) < (0.75 if style == "casual" else 0.55) * min(len(clean), len(dictated)):
        return "shortened"
    return None


def wrong_numbers(dictated, clean, answer):
    said, meant, written = (set(number_counts(text)) for text in (dictated, clean, answer))
    if written - said:
        return "new number"
    if (meant & said) - written:
        return "lost number"
    # A detail the speaker took back is in the dictation but not in what was meant.
    if (said - meant) & written:
        return "kept a taken-back detail"
    return None


def not_cleaned(clean, answer):
    if re.search(r"\b(?:um+|uh+|er|erm)\b", answer, re.I):
        return True
    return bool(
        re.search(r"\b(\w{2,}) \1\b", answer, re.I)
        and not re.search(r"\b(\w{2,}),? \1\b", clean, re.I)
    )


def wrong_feeling(dictated, clean, answer):
    meant, written = NEGATION.findall(clean), NEGATION.findall(answer)
    if bool(meant) != bool(written):
        return "yes/no"
    if abs(len(meant) - len(written)) > 1:
        return "yes/no count"
    if (swear_counts(dictated) & swear_counts(clean)) - swear_counts(answer):
        return "lost swearing"
    if swear_counts(answer) - swear_counts(dictated):
        return "new swearing"
    return None


def wrong_words(style, dictated, clean, answer):
    said, meant = set(words_in(dictated)), set(words_in(clean))
    written = words_in(answer)
    if any(not sounds_near(name, said) for name in names_in(answer)):
        return "new name"
    if any(name in said and name not in written for name in names_in(clean)):
        return "lost name"
    new = [
        word
        for word in written
        if word not in said
        and word not in FUNCTION_WORDS
        and len(word) > 2
        and not sounds_near(word, said)
    ]
    made_up = [
        word
        for word in new
        if not sounds_near(word, meant) and not (style == "polished" and word in POLISHED_WORDS)
    ]
    count = len(written)
    if len(made_up) > (0 if style == "casual" else max(1, 0.08 * count)):
        return "made-up words"
    if len(new) > (max(1, 0.06 * count) if style == "casual" else max(2, 0.2 * count)):
        return "too many new words"
    return None


def rejection(style, dictated, clean, answer):
    """Why an answer cannot be used, or None. The clean text is the message behind the dictation."""
    if not answer:
        return "empty"
    if ODD_FORM.search(answer):
        return "form"
    return (
        wrong_length(style, words_in(dictated), words_in(clean), words_in(answer))
        or wrong_numbers(dictated, clean, answer)
        or ("not cleaned" if not_cleaned(clean, answer) else None)
        or wrong_feeling(dictated, clean, answer)
        or wrong_words(style, dictated, clean, answer)
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", help="rows written by gen_finish.py and gather.py")
    parser.add_argument("output", help="the same rows, without the rejected answers")
    parser.add_argument(
        "--show-dropped", type=int, default=0, help="examples to print of every reason to reject"
    )
    args = parser.parse_args()

    outcomes, examples = Counter(), {}
    with open(args.output, "w", encoding="utf-8") as output:
        for row in read_jsonl(args.source):
            for style in ("casual", "polished"):
                if not row.get(style):
                    row[style] = None
                elif row.get("fixed") == style:
                    outcomes[style, "known answer"] += 1
                else:
                    answer = row[style].translate(STRAIGHT_QUOTES).strip()
                    reason = rejection(style, row["base"], row["clean"], answer)
                    outcomes[style, reason or "kept"] += 1
                    if reason:
                        shown = examples.setdefault((style, reason), [])
                        shown.append((row["base"][:300], answer[:300]))
                    row[style] = None if reason else answer
            if row["casual"] or row["polished"]:
                output.write(json.dumps(row, ensure_ascii=False) + "\n")
    for (style, outcome), count in outcomes.most_common():
        print(style, outcome, count)
    if args.show_dropped:
        for (style, reason), shown in examples.items():
            for dictated, answer in shown[: args.show_dropped]:
                print("==", style, reason, "\n  dictated", dictated, "\n  answer  ", answer)


if __name__ == "__main__":
    main()
