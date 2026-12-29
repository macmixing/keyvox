#!/usr/bin/env python3
"""Gathers the dictations the teacher finishes, before and after the app's cleanup.

"transcripts" picks one transcript of every recording and adds the sound-alike rows. The app's
cleanup then adds "base" to each row. "wants" sets which answers each row still needs.
"""
import argparse
import collections
import random
import re

import blocked_words
from jsonl import read_jsonl, write_jsonl

RECOGNIZERS = ("parakeet", "whisper")
ODD_CHARACTER = re.compile(r"[^\x00-\x7f’‘“”é£€ñü]")
ODD_CHARACTER_IN_MESSAGE = re.compile(r"[^\x00-\x7fé£€ñü]")
SOUND_ALIKES = "alike"


def usable(heard, recording):
    """Whether a transcript is about as long as what was said."""
    count, said = len(heard.split()), len(recording["say"].split())
    return (
        5 <= count <= 230
        and 0.6 * said <= count <= 1.6 * said + 4
        and not ODD_CHARACTER.search(heard)
        and not blocked_words.holds_blocked_word(heard + " " + recording["casual"])
    )


def pick_transcripts(folder, name, most, rng):
    """One transcript for each of up to this many recordings, from either dictation model."""
    recordings = {row["id"]: row for row in read_jsonl(f"{folder}/{name}.jsonl")}
    heard = collections.defaultdict(dict)
    for recognizer in RECOGNIZERS:
        for row in read_jsonl(f"{folder}/{name}.{recognizer}.jsonl"):
            heard[row["id"]][recognizer] = row["text"].strip()
    ids = [row_id for row_id in heard if row_id in recordings]
    rng.shuffle(ids)
    rows = []
    for row_id in ids[:most]:
        recognizer = rng.choice(RECOGNIZERS)
        text, recording = heard[row_id].get(recognizer, ""), recordings[row_id]
        if usable(text, recording):
            rows.append(
                {
                    "id": row_id + recognizer[0],
                    "text": text,
                    "clean": recording["casual"],
                    "src": name,
                }
            )
    print(name, "recordings", len(recordings), "used", len(rows))
    return rows


def gather_transcripts(args):
    blocked_words.load(args.blocked_words)
    rng = random.Random(args.seed)
    rows = []
    for recording_set in args.recordings:
        name, _, most = recording_set.partition(":")
        rows += pick_transcripts(args.speech, name, int(most), rng)
    sound_alikes = [
        {**row, "src": SOUND_ALIKES}
        for row in read_jsonl(args.sound_alikes)
        if not ODD_CHARACTER_IN_MESSAGE.search(row["clean"])
        and not blocked_words.holds_blocked_word(row["clean"])
    ]
    print("sound-alikes", len(sound_alikes))
    write_jsonl(args.output, rows + sound_alikes)


def gather_wants(args):
    """A sound-alike row already has its Casual answer, and two of three get a Polished one."""
    needed, known = [], []
    sound_alikes = 0
    for row in read_jsonl(args.source):
        if row["src"] != SOUND_ALIKES:
            row["want"] = ["casual", "polished"]
            needed.append(row)
            continue
        sound_alikes += 1
        row["casual"], row["fixed"] = row["clean"], "casual"
        if sound_alikes % 3:
            row["want"] = ["polished"]
            needed.append(row)
        else:
            row["polished"] = None
            known.append(row)
    write_jsonl(args.needed, needed)
    write_jsonl(args.known, known)
    wanted = sum(len(row["want"]) for row in needed)
    print(len(needed) + len(known), "rows,", wanted, "answers to write")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)

    transcripts = commands.add_parser("transcripts", help="before the app's cleanup")
    transcripts.add_argument(
        "speech", help="folder with <set>.jsonl, <set>.parakeet.jsonl and <set>.whisper.jsonl"
    )
    transcripts.add_argument("sound_alikes", help="rows written by swap_sound_alikes.py")
    transcripts.add_argument("output")
    transcripts.add_argument("seed", type=int)
    transcripts.add_argument(
        "--recordings",
        nargs="+",
        required=True,
        metavar="SET:MOST",
        help="a set of recordings, and the most of them to look at",
    )
    transcripts.add_argument(
        "--blocked-words",
        required=True,
        help="words or regular expressions, one per line, that no message may hold",
    )
    transcripts.set_defaults(run=gather_transcripts)

    wants = commands.add_parser("wants", help="after the app's cleanup")
    wants.add_argument("source", help='the gathered rows, each with its "base" text')
    wants.add_argument("needed", help="rows for gen_finish.py")
    wants.add_argument("known", help="rows that already have every answer they get")
    wants.set_defaults(run=gather_wants)

    args = parser.parse_args()
    args.run(args)


if __name__ == "__main__":
    main()
