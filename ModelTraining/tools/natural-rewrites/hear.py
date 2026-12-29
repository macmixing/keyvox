#!/usr/bin/env python3
"""Pairs what the dictation models heard with the finished text.

Keeps only recordings whose words really match, and carries misheard words into the answer.
"""
import argparse
import collections
import difflib
import json
import os
import re

from corrupt import ONES, TENS, ordinal_words
from jsonl import read_jsonl
from message_rules import is_subsequence

UNIT_VALUES = {word: i for i, word in enumerate(ONES)} | {"oh": 0}
TENS_VALUES = {word: i * 10 for i, word in enumerate(TENS) if i > 1}
ORDINAL_VALUES = {ordinal_words(n): n for n in range(1, 32)}
# Fillers and units that a dictation model may drop or write as a symbol.
IGNORED_WORDS = {
    "um", "uh", "er", "hm", "mm", "erm", "umm", "uhm", "hmm", "ah", "err", "ehm", "urm", "dollar",
    "dollars", "bucks", "pounds", "percent", "cents", "o'clock", "quid",
}
NEGATIONS = {
    "not", "no", "never", "don't", "didn't", "isn't", "wasn't", "can't", "won't", "doesn't",
    "aren't",
}
MARKER_WORDS = {"wait", "sorry", "scratch", "rather", "actually", "mean", "no"}
STRAY_SOUNDS = {"ur", "er", "a", "oh", "and", "hmm", "ah", "i"}
# Stands in for a stray sound, so it never matches a word.
REMOVED = "\0"

# A word in its normal form, and where it starts and ends in the text.
# Numbers are "#" and their digits, however they were written.
Token = collections.namedtuple("Token", "word start end")


def number_value(words):
    """The value of number words such as "two thousand five hundred"."""
    total = part = 0
    for word in words:
        if word == "a":
            part = 1
        elif word in UNIT_VALUES:
            part += UNIT_VALUES[word]
        elif word in TENS_VALUES:
            part += TENS_VALUES[word]
        elif word == "hundred":
            part *= 100
        elif word == "thousand":
            total += part * 1000
            part = 0
    return total + part


def read_number_words(raw, i, text):
    """Reads the number words from position i on: their digits, the next position, and their end."""
    start = raw[i].start
    current, digits, last = 0, "", None
    end = raw[i].end
    while i < len(raw):
        word = raw[i].word
        if word == "a" and last is None:
            current, kind = 1, "unit"
        elif word in TENS_VALUES:
            if last in ("tens", "unit"):
                digits += str(current)
                current = 0
            current += TENS_VALUES[word]
            kind = "tens"
        elif word in UNIT_VALUES and (word != "oh" or last):
            value = UNIT_VALUES[word]
            if last == "unit" or (last == "tens" and (value > 9 or value == 0)):
                digits += str(current)
                current = 0
            current += value
            kind = "unit"
        elif word in ORDINAL_VALUES and last in (None, "tens"):
            current += ORDINAL_VALUES[word]
            kind = "ordinal"
        elif word == "hundred" and last:
            current *= 100
            kind = "hundred"
        elif word == "thousand" and last:
            current *= 1000
            kind = "thousand"
        elif (
            word == "and"
            and last in ("hundred", "thousand")
            and i + 1 < len(raw)
            and (raw[i + 1].word in UNIT_VALUES or raw[i + 1].word in TENS_VALUES)
        ):
            i += 1
            continue
        else:
            break
        last = kind
        end = raw[i].end
        i += 1
        if kind == "ordinal":
            break
    words = re.findall(r"[a-z]+", text[start:end].lower())
    if "thousand" in words or "hundred" in words:
        current, digits = number_value(words), ""
    return digits + str(current), i, end


def starts_number(raw, i):
    word = raw[i].word
    return (
        (word in UNIT_VALUES and word != "oh")
        or word in TENS_VALUES
        or (word in ORDINAL_VALUES and word != "second")
        or (word == "a" and i + 1 < len(raw) and raw[i + 1].word in ("hundred", "thousand"))
    )


def tokenize(text):
    """The words of a text, with every number reduced to its digits."""
    pattern = (
        r"[ap]\.m\.?|\d[\d,.:]*\d(?:st|nd|rd|th)?|\d(?:st|nd|rd|th)?|[A-Za-zéñü]+(?:'[A-Za-z]+)*"
    )
    raw = [
        Token(match[0].lower().strip("'"), match.start(), match.end())
        for match in re.finditer(pattern, text.replace("’", "'"))
    ]
    out = []
    i = 0
    while i < len(raw):
        word, start, end = raw[i]
        if word in IGNORED_WORDS:
            i += 1
            continue
        digits = None
        if word[0].isdigit():
            digits = re.sub(r"\D", "", re.sub(r"(st|nd|rd|th)$", "", re.sub(r":00$", "", word)))
            i += 1
        elif starts_number(raw, i):
            digits, i, end = read_number_words(raw, i, text)
        else:
            if word in ("a.m", "a.m.", "p.m", "p.m."):
                word = word[0] + "m"
            i += 1

        if digits is None:
            out.append(Token(word, start, end))
        elif (
            out
            and out[-1].word[0] == "#"
            and not re.search(r"[.!?,]\s*$", text[out[-1].end : start] + " ")
        ):
            out[-1] = Token(out[-1].word + digits, out[-1].start, end)
        else:
            out.append(Token("#" + digits, start, end))
    return out


def find_place(said_words, i, j, text):
    """Where the finished text holds the said words i to j.

    Returns None when they are not in it, because the speaker took them back, and False when the
    place is not clear.
    """
    text = text.replace("’", "'")
    body = r"[\s-]+".join(re.escape(word) for word in said_words[i:j])
    left, right = r"(?<![\w'])", r"(?![\w'])"
    patterns = [left + "(" + body + ")" + right]
    if i:
        patterns.append(left + re.escape(said_words[i - 1]) + r"[,.?!]?\s+(" + body + ")" + right)
    if j < len(said_words):
        patterns.append(left + "(" + body + r")[,.?!]?\s+" + re.escape(said_words[j]) + right)
    if not re.search(patterns[0], text, re.I):
        return None
    for pattern in patterns:
        matches = list(re.finditer(pattern, text, re.I))
        if len(matches) == 1:
            return matches[0]
    return False


def put_heard_words(text, place, heard_words):
    """Writes the heard words over the said ones, with the capitals the place needs."""
    said, start, end = place[1], place.start(1), place.end(1)
    starts_sentence = start == 0 or re.search(r"[.!?][\"']?\s+[\"']?$", text[:start])
    first_person = heard_words.split()[0] in ("I", "I'm", "I'll", "I've", "I'd")
    only_first_capital = heard_words[1:] == heard_words[1:].lower()
    if heard_words != heard_words.lower() and first_person:
        written = heard_words
    elif only_first_capital and not (said[0].isupper() and not starts_sentence):
        written = heard_words.lower()
    else:
        written = heard_words
    if starts_sentence:
        written = written[0].upper() + written[1:]
    return text[:start] + re.sub(r"[.,?!]", "", written) + text[end:]


def use_heard_digits(text, heard):
    """Small counts stay in the form that was heard."""
    for word in set(re.findall(r"\b(two|three|four|five|six|seven|eight|nine)\b", text)):
        digit = str(UNIT_VALUES[word])
        heard_digit = re.search(rf"(?<![\d.,:$]){digit}(?![\d:%]|[.,]\d)", heard)
        if heard_digit and not re.search(rf"\b{word}\b", heard, re.I):
            text = re.sub(rf"\b{word}\b", digit, text)
    return text


def copy_paragraph_breaks(text, heard, heard_tokens, heard_words):
    """Adds the paragraph breaks the app put between sentences.

    Returns None when a break falls in the middle of a sentence.
    """
    tokens = tokenize(text)
    blocks = difflib.SequenceMatcher(
        None, heard_words, [token.word for token in tokens], autojunk=False
    ).get_matching_blocks()
    in_text = {block.a + k: block.b + k for block in blocks for k in range(block.size)}
    cuts = set()
    for line_break in re.finditer(r"\n\n", heard):
        after = next(
            (k for k, token in enumerate(heard_tokens) if token.start >= line_break.end()), None
        )
        if after is None:
            return None
        nearby = range(after, min(len(heard_words), after + 6))
        j = next((in_text[k] for k in nearby if k in in_text), None)
        if not j:
            return None
        previous_end = tokens[j - 1].end
        between = text[previous_end : tokens[j].start]
        if not re.search(r"[.!?][\"']?\s+[\"'$]?$", between):
            return None
        cuts.add(previous_end + re.search(r"\s+", between).start())
    for cut in sorted(cuts, reverse=True):
        text = text[:cut] + "\n\n" + text[cut:].lstrip()
    return text


def pair(recording, heard):
    """The finished versions that fit what was heard, or the reason to drop the recording."""
    if not heard:
        return "nothing heard"
    heard_tokens = tokenize(heard)
    said_words = [token.word for token in tokenize(recording["say"])]
    heard_words = [token.word for token in heard_tokens]
    versions = {style: recording[style] for style in ("casual", "polished")}

    misheard = 0
    changes = difflib.SequenceMatcher(None, said_words, heard_words, autojunk=False).get_opcodes()
    for change, i, j, p, q in changes:
        if change == "equal":
            continue
        if change == "insert":
            if q - p == 1 and heard_words[p] in STRAY_SOUNDS:
                heard_words[p] = REMOVED
                continue
            return "extra words"
        said, new = said_words[i:j], heard_words[p:q]
        if change == "delete":
            if set(said) & MARKER_WORDS:
                return "correction word missing"
            continue
        same_letters = "".join(said).replace("'", "") == "".join(new).replace("'", "")
        if any(word[0] == "#" for word in said + new):
            return "number misheard"
        if not same_letters and (j - i > 3 or q - p > 3):
            return "too different"
        if (not same_letters and set(said) & (MARKER_WORDS | NEGATIONS)) or (
            set(new) & NEGATIONS - set(said)
        ):
            return "correction word misheard"
        misheard += 0 if same_letters else j - i
        written = heard[heard_tokens[p].start : heard_tokens[q - 1].end]
        for style, text in versions.items():
            if not text:
                continue
            place = find_place(said_words, i, j, text)
            if place is None:
                continue
            if not place or "\n" in place[1]:
                return "unclear place"
            versions[style] = put_heard_words(text, place, written)
    if misheard > 1 + len(said_words) * 0.07:
        return "too many misheard"

    for style, text in versions.items():
        if not text:
            continue
        text = use_heard_digits(text, heard)
        words = [token.word for token in tokenize(text)]
        if style == "casual" and not is_subsequence(words, heard_words):
            return "answer not in what was heard"
        if text.count("$") > len(re.findall(r"\$|dollar|buck", heard, re.I)) or text.count(
            "%"
        ) > len(re.findall(r"%|percent", heard, re.I)):
            return "money sign lost"
        if "\n\n" in heard:
            text = copy_paragraph_breaks(text, heard, heard_tokens, heard_words)
            if text is None:
                return "break in the middle"
        versions[style] = text
    return versions


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("said", help="rows written by sayrows.py")
    parser.add_argument("output")
    parser.add_argument(
        "heard",
        nargs="+",
        help="one file per dictation model, rows with the recording's id and the text it heard",
    )
    parser.add_argument(
        "--show-dropped", action="store_true", help="print one example of every reason to drop"
    )
    args = parser.parse_args()

    recordings = {row["id"]: row for row in read_jsonl(args.said)}
    examples = {}
    with open(args.output, "w", encoding="utf-8") as output:
        for path in args.heard:
            recognizer = re.sub(r"\.jsonl", "", os.path.basename(path))
            outcomes = collections.Counter()
            for row in read_jsonl(path):
                recording = recordings.get(row["id"])
                if not recording:
                    continue
                heard = row["text"].strip()
                versions = pair(recording, heard)
                if isinstance(versions, str):
                    outcomes[versions] += 1
                    examples.setdefault(versions, (recording["say"][:230], row["text"][:230]))
                    continue
                outcomes["kept"] += 1
                pair_row = {
                    "id": row["id"] + recognizer[:1],
                    "messages": recording["messages"],
                    "text": heard,
                    "casual": versions["casual"],
                    "polished": versions["polished"],
                    "mode": "heard-" + recognizer,
                    "kind": "heard",
                }
                output.write(json.dumps(pair_row, ensure_ascii=False) + "\n")
            print(recognizer, dict(outcomes.most_common()))
    if args.show_dropped:
        for reason, (said, heard) in examples.items():
            print("==", reason, "\n  said ", said, "\n  heard", heard)


if __name__ == "__main__":
    main()
