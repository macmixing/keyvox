#!/usr/bin/env python3
"""Writes finished messages down the way a speech recognizer would, a few times over.

The damage changes along a long message, as it does in a real dictation. Only what was heard
changes. The finished text stays, except where a word is lost for good: then the answer loses it
too, so an adapter does not learn to guess.
"""
import argparse
import math
import random
import re
from collections import Counter

import corrupt
import repairs
from answer_facts import SWEARING
from jsonl import read_jsonl, write_jsonl
from message_sentences import each_line, line_sentences, message_sentences
from sound_alikes import read_names, sound_alikes, word_ranks
from swap_sound_alikes import SENTENCE_BREAKS, UNRANKED, swaps_for

SWAPPABLE_WORD = re.compile(r"(?<![\w'])[A-Za-z]+(?:'[a-z]+)?(?![\w'])")
WHOLE_WORD = r"(?<![\w'$.-]){}(?![\w'-])"
# How often a word has to be in the messages before it can replace another one.
OFTEN = 4
# Losing one of these would turn the meaning around.
NEGATIONS = ("not", "no", "never")

# How likely every kind of damage is: over a whole message, and for parts of a long one.
WHOLE_DAMAGE = {
    "ok": 2, "light": 4, "runon": 3, "breaks": 4, "mess": 2, "bare": 1.2, "barecased": 1.2,
    "caps": 0.6,
}
PART_DAMAGE = {"ok": 3, "light": 5, "runon": 4, "breaks": 4, "mess": 2, "barecased": 2}
LONG = 30
VERY_LONG = 100
LETTERS = "abdefg"


def one_of(weights, rng):
    return rng.choices(list(weights), list(weights.values()))[0]


def with_repairs(text, share, rng):
    """Adds dropped starts, corrected details and repeats to a share of the sentences."""

    def change(line):
        return " ".join(
            (repairs.repair(sentence, rng) or sentence)
            if len(sentence.split()) > 4 and '"' not in sentence and rng.random() < share
            else sentence
            for sentence in line_sentences(line)
        )

    return each_line(text, change)


class SoundAlikes:
    """Swaps words for ones that sound the same, the commoner ones more often."""

    def __init__(self, dictionary, vocabulary, names, words):
        ranks = word_ranks(vocabulary)
        with open(words, encoding="utf-8") as handle:
            usable = {line.strip().lower() for line in handle}
        self.swaps = {
            word: (others, [1 / math.sqrt(1 + ranks.get(other, UNRANKED)) for other in others])
            for word, others in swaps_for(
                sound_alikes(dictionary, ranks, read_names(names)), usable
            ).items()
        }

    def swap(self, text, share, rng):
        places = [
            match
            for match in SWAPPABLE_WORD.finditer(text)
            if match[0].lower() in self.swaps
            and (
                match[0].islower()
                or match.start() == 0
                or text[max(0, match.start() - 2) : match.start()] in SENTENCE_BREAKS
            )
        ]
        count = max(1, round(len(text.split()) * share))
        for match in sorted(
            rng.sample(places, min(count, len(places))), key=lambda match: -match.start()
        ):
            other = rng.choices(*self.swaps[match[0].lower()])[0]
            written = other.capitalize() if match[0][0].isupper() else other
            text = text[: match.start()] + written + text[match.end() :]
        return text


def lose_words(texts, common_words, rng):
    """The same words misheard or missing in every text, where nobody could put them right."""
    for _ in range(rng.choice([1, 2, 3, 5])):
        candidates = [
            word
            for word in set(re.findall(r"(?<= )[a-z']{2,}(?=[ ,.?!])", texts[0]))
            if word not in NEGATIONS
            and not word.endswith("n't")
            and all(
                len(re.findall(WHOLE_WORD.format(re.escape(word)), text, re.I)) == 1
                for text in texts
            )
        ]
        if not candidates:
            break
        word = rng.choice(sorted(candidates))
        other = "" if rng.random() < 0.35 else rng.choice(common_words)
        if other:
            pattern = WHOLE_WORD.format(re.escape(word))
        else:
            pattern = " " + re.escape(word) + r"(?![\w'-])"
        texts = [re.sub(pattern, other, text) for text in texts]
    return texts


def half_thoughts(text, rng):
    """Some sentences without their end or their beginning. A speaker means them as they are."""
    sentences = []
    for sentence in message_sentences(text):
        words = sentence.split()
        draw = rng.random()
        if len(words) > 7 and draw < 0.22:
            kept = " ".join(words[: rng.randint(3, len(words) - 2)]).replace('"', "")
            sentence = re.sub(r"[,.?!]*$", "", kept) + "."
        elif len(words) > 9 and draw < 0.36:
            sentence = corrupt.capitalized(" ".join(words[rng.randint(2, 5) :])).replace('"', "")
        sentences.append(sentence)
    return " ".join(sentences)


def without_quotation_marks(text, rng):
    """A recognizer almost never writes them."""
    if rng.random() >= 0.93:
        return text
    return re.sub(r'(?<!\w)"|"(?!\w)|(?<=\w)"|(?<=[.,?!])"', "", text)


def damaged_in_parts(text, spell_share, rng):
    """Damages every few sentences in another way."""

    def change(line):
        sentences = line_sentences(line)
        parts, i = [], 0
        while i < len(sentences):
            count = rng.choice([1, 2, 3, 4, 6])
            mode = one_of(PART_DAMAGE, rng)
            part = corrupt.damage(" ".join(sentences[i : i + count]), rng, mode, 0, spell_share)
            if (
                mode in ("runon", "barecased", "mess")
                and i + count < len(sentences)
                and rng.random() < 0.5
            ):
                part = re.sub(r"[.?!]$", "", part)
            parts.append(part)
            i += count
        return " ".join(parts)

    return each_line(text, change)


def damaged(text, words, spell_share, rng):
    if words > LONG:
        draw = rng.random()
        if draw < 0.42:
            return damaged_in_parts(text, spell_share, rng)
        if draw < 0.56:
            mode = rng.choice(["bare", "barecased", "barecased", "runon"])
            return corrupt.damage(text, rng, mode, 0, spell_share)
    return corrupt.damage(text, rng, one_of(WHOLE_DAMAGE, rng), 0, spell_share)


def heard_half_thoughts(message, rng):
    """What was heard of a message with half thoughts, and the message itself."""
    text = half_thoughts(message, rng)
    if rng.random() < 0.5:
        return damaged_in_parts(without_quotation_marks(text, rng), 0, rng), text
    heard = without_quotation_marks(text, rng)
    mode = rng.choice(["ok", "light", "breaks"])
    return corrupt.damage(heard, rng, mode, rng.choice([0, 0, 0.02]), 0), text


def heard_copy(row, sound_swaps, common_words, rng):
    """One recognizer's version of a message, with the finished texts that belong to it."""
    message, casual, polished = row["casual"], row["casual"], row["polished"]
    words = len(message.split())
    with_slips = bool(row.get("say")) and rng.random() < 0.75
    text = row["say"] if with_slips else message
    if "\n" in message and rng.random() < 0.3:
        # No break was heard, so none is expected back.
        text, casual = (re.sub(r"\n+", " ", x) for x in (text, casual))
        polished = polished and re.sub(r"\n+", " ", polished)
    # A text of several sentences that went through with_repairs is a new string, so it counts as
    # changed even when no repair fitted.
    unchanged = text is message
    if (unchanged or not row.get("say")) and rng.random() < 0.32:
        share = rng.choice([0.08, 0.15, 0.25]) if words > LONG else 0.6
        text = with_repairs(text, share, rng)
        unchanged = text is message
    if unchanged and rng.random() < 0.2:
        texts = [text, casual] + ([polished] if polished else [])
        text, casual, *rest = lose_words(texts, common_words, rng)
        polished = rest[0] if rest else None
    text = without_quotation_marks(text, rng)
    if rng.random() < 0.22:
        text = sound_swaps.swap(text, rng.choice([0.01, 0.02, 0.04]), rng)
    has_fillers = text is not message and "um" in text.lower()
    filler_rate = 0 if has_fillers else rng.choice([0, 0, 0.015, 0.04])
    spell_share = rng.choice([0, 0.4, 0.9])
    if filler_rate:
        text = each_line(text, lambda line: corrupt.disfluency(line, rng, filler_rate))
    return damaged(text, words, spell_share, rng), casual, polished


def heard_rows(row, copies, sound_swaps, common_words, rng):
    message, polished = row["casual"], row["polished"]
    words = len(message.split())
    if words > 25 and rng.random() < 0.22:
        yield "l", *heard_half_thoughts(message, rng), None
    for i in range(copies + (words > VERY_LONG)):
        yield LETTERS[i], *heard_copy(row, sound_swaps, common_words, rng)
    # Some rows are already right, so both styles learn to leave good text alone.
    if rng.random() < 0.3:
        yield "c", message, message, polished
    if polished and rng.random() < 0.35:
        yield "p", polished, None, polished


def often_used(messages):
    counts = Counter(
        word
        for message in messages
        for word in re.findall(r"(?<![\w'])[a-z]{3,}(?![\w'])", message)
    )
    return sorted(word for word, count in counts.items() if count >= OFTEN)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("messages")
    parser.add_argument("output")
    parser.add_argument("seed", type=int)
    parser.add_argument("copies", type=int, help="versions of every message. Long ones get one more")
    parser.add_argument("--dictionary", required=True, help="cmudict.dict")
    parser.add_argument("--vocabulary", required=True, help="one word per line, commonest first")
    parser.add_argument("--names", required=True, help="lines that start with a name")
    parser.add_argument("--words", required=True, help="one word per line. Only these are swapped")
    args = parser.parse_args()

    rng = random.Random(args.seed)
    rows = read_jsonl(args.messages)
    messages = [row["casual"] for row in rows]
    corrupt.init_common(messages)
    repairs.init(
        [message for message in messages if "\n" not in message],
        corrupt.COMMON_WORDS,
        unusable=SWEARING,
    )
    common_words = often_used(messages)
    sound_swaps = SoundAlikes(args.dictionary, args.vocabulary, args.names, args.words)
    heard = [
        {"id": f"{row['id']}-{letter}", "text": text, "casual": casual, "polished": polished}
        for row in rows
        for letter, text, casual, polished in heard_rows(
            row, args.copies, sound_swaps, common_words, rng
        )
    ]
    write_jsonl(args.output, heard)
    print(len(rows), "messages,", len(heard), "rows")


if __name__ == "__main__":
    main()
