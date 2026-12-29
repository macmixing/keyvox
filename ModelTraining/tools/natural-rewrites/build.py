#!/usr/bin/env python3
"""Checks teacher output, then makes (recognizer text, finished text) pairs from it.

Each output row still needs the app's own dictation cleanup, which adds the "base" text that
mix.py reads.
"""
import argparse
import random
import re

import blocked_words
import message_rules
import repairs
from corrupt import COMMON_WORDS, damage, init_common
from jsonl import write_jsonl
from message_rules import app_forms, checked_versions, good_clean, message_key, vary

# How often each kind of recognizer damage is used.
MODES = [
    ("ok", 0.17), ("light", 0.28), ("breaks", 0.16), ("runon", 0.17),
    ("mess", 0.08), ("bare", 0.06), ("barecased", 0.04), ("caps", 0.04),
]
CASUAL_WORDS = r"gonna|wanna|gotta|kinda|ain't"


def sentences(text):
    return re.split(r"(?<=[.!?])\s+", text)


def short_openers(messages):
    """Sentences of up to four words that can open another message."""
    return sorted(
        {
            sentence
            for text in messages
            for sentence in sentences(text)
            if 1 <= len(sentence.split()) <= 4
            and sentence[:1].isupper()
            and good_clean(sentence + " Ok.")
            and "like" not in sentence
            and not re.search(CASUAL_WORDS, sentence)
        }
    )


def list_leads(messages):
    """Short sentences that can lead into a list."""
    found = dict.fromkeys(
        re.sub(r"[.?!]$", "", sentence) for text in messages for sentence in sentences(text)
    )
    opening = (
        r"^(I|We|You|Can|Please|Get|Buy|Bring|Grab|Pick|Remember|Here|The|My|Our)\b"
    )
    return [
        lead
        for lead in found
        if 3 <= len(lead.split()) <= 9
        and re.match(opening, lead)
        and "," not in lead
        and good_clean(lead + ".")
    ]


def message_rows(rows, openers, rng, copies, unchanged_share, stats):
    """Yields the given number of damaged copies of every message."""
    for row in rows:
        versions = checked_versions(row)
        if not versions:
            continue
        original, spoken_original, polished_original = versions
        stats["clean"] += 1
        stats["spoken"] += bool(spoken_original)
        stats["polished"] += bool(polished_original)
        for copy in range(copies):
            clean, spoken, polished = versions
            if rng.random() < 0.6:
                clean, spoken, polished = vary(list(versions), rng)
            if rng.random() < 0.07 and openers and "\n" not in clean:
                opener = rng.choice(openers) + " "
                clean = opener + clean
                spoken = spoken and opener + spoken
                polished = polished and opener + polished

            mode = rng.choices([m for m, _ in MODES], [weight for _, weight in MODES])[0]
            unchanged = rng.random() < unchanged_share
            if spoken and copy % 3 == 0:
                kind, said = "spoken", spoken
            elif rng.random() < 0.3:
                kind, said = "repair", repairs.repair(clean, rng) or clean
            else:
                kind, said = "plain", clean

            if unchanged:
                text = clean
            else:
                # A message that already holds a disfluency gets fewer new fillers.
                already_disfluent = said is not clean and rng.random() < 0.65
                filler_rate = 0 if already_disfluent else rng.choice([0, 0, 0.03, 0.06, 0.1])
                text = damage(said, rng, mode, filler_rate, rng.choice([0, 0.3, 0.8, 1]))
            yield {
                "messages": [message_key(original)],
                "text": text,
                "casual": clean,
                "polished": polished,
                "mode": "ident" if unchanged else mode,
                "kind": kind,
            }


def list_item(rng):
    noun = rng.choice(repairs.NOUNS)
    draw = rng.random()
    if draw < 0.6:
        return noun
    if draw < 0.75:
        return rng.choice(repairs.NOUNS) + " and " + noun
    if draw < 0.85:
        return "the " + noun
    return "call " + rng.choice(repairs.NAMES)


def said_list(finished, rng):
    """A finished list as the app's list step writes it from a dictation."""
    out = []
    for line in finished.split("\n"):
        item = re.match(r"^(\d+\. )(.*)$", line)
        if item:
            body = item[2]
            if rng.random() < 0.5:
                body = body[0].lower() + body[1:]
            if rng.random() < 0.3:
                filler = rng.choice(["Um, ", "Uh, ", "uh ", "Um "])
                body = filler + body[0].lower() + body[1:]
            line = item[1] + body
        elif line and rng.random() < 0.3:
            line = damage(line, rng, "light", 0.06, 0.5)
        out.append(line)
    return "\n".join(out)


def list_rows(rows, leads, rng):
    """Yields short lists: a lead-in with a colon, then items of one to four words."""
    for _ in range(len(rows) // 14 if leads else 0):
        items = [list_item(rng) for _ in range(rng.randint(2, 6))]
        end = rng.choice(["", "", "."])
        finished = rng.choice(leads) + ":\n\n" + "\n".join(
            f"{number}. {item[0].upper() + item[1:]}{end}" for number, item in enumerate(items, 1)
        )
        used = [message_key(finished)]
        if rng.random() < 0.35:
            message = app_forms(rng.choice(rows)["clean"])
            used.append(message_key(message))
            finished = message.split("\n")[0] + "\n\n" + finished
        if not good_clean(re.sub(r"(?<=[a-z])$", ".", finished)):
            continue
        casual_words = re.search(r"\b(like|" + CASUAL_WORDS + r")\b", finished)
        yield {
            "messages": used,
            "text": said_list(finished, rng),
            "casual": finished,
            "polished": None if casual_words else finished,
            "mode": "list",
            "kind": "list",
        }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", help="teacher rows with clean, spoken and polished text")
    parser.add_argument("output", help="pairs to write")
    parser.add_argument("seed", type=int)
    parser.add_argument("copies", type=int, help="damaged copies of each message")
    parser.add_argument(
        "unchanged_share",
        type=float,
        nargs="?",
        default=0.28,
        help="share of rows whose input is already finished",
    )
    parser.add_argument("--blocked-words", help="words or patterns no message may hold")
    args = parser.parse_args()
    if args.blocked_words:
        blocked_words.load(args.blocked_words)

    rng = random.Random(args.seed)
    rows = message_rules.read_messages([args.source])
    init_common([row["clean"] for row in rows])
    messages = [app_forms(row["clean"]) for row in rows]
    repairs.init([text for text in messages if good_clean(text)], COMMON_WORDS)

    stats = {"total": len(rows), "clean": 0, "spoken": 0, "polished": 0, "list": 0}
    openers, leads = short_openers(messages), list_leads(messages)
    pairs = list(message_rows(rows, openers, rng, args.copies, args.unchanged_share, stats))
    lists = list(list_rows(rows, leads, rng))
    stats["list"] = len(lists)
    write_jsonl(
        args.output,
        [{"id": f"{args.seed}-{count}", **row} for count, row in enumerate(pairs + lists)],
    )
    print(stats, len(pairs + lists))


if __name__ == "__main__":
    main()
