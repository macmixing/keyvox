#!/usr/bin/env python3
"""The teacher writes messages one small job at a time, so code can check every step.

write      a finished message in the speaker's own voice, or with --rambling a long stream of talk
           without any punctuation
slip       the same message with marked slips. Taking them out has to give the message back
edit       the Polished version of a message
punctuate  only the punctuation of a text, or with --rambling the punctuation of the stream
"""
import argparse
import json
import random
import time
from collections import defaultdict

import message_prompts as prompts
from gen_finish import finished_ids
from jsonl import read_jsonl
from teacher import SharedStart, Teacher

BATCH_SIZE = 96
PREFILL_BATCH_SIZE = 16
# Texts of like length are read together, out of this many batches at a time.
SORTED_BATCHES = 4

ONE_SLIP = "Add one slip."
SLIP_REQUESTS = [
    ONE_SLIP,
    "Add two or three slips.",
    "Add several slips: um and uh, a repeated word, one dropped start.",
    "Add one corrected detail and one other slip.",
    "Add many slips all through, with two or three dropped starts.",
    "Add two corrected details.",
]
# The requests that fit into a message of fewer than SHORT words.
SHORT_SLIP_REQUESTS = SLIP_REQUESTS[:4]
SHORT = 30
LONG = 60
# Only longer messages than these are asked for in several paragraphs.
PARAGRAPH_WORDS = 70
RAMBLE_PARAGRAPH_WORDS = 90


def weighted(choices, rng):
    return rng.choices([value for value, _ in choices], [weight for _, weight in choices])[0]


class Material:
    """The situations and names of gen_situations.py."""

    def __init__(self, path):
        lists = defaultdict(list)
        first_names = defaultdict(list)
        for row in read_jsonl(path):
            if row["list"] == "first_names":
                first_names[row["subject"]].append(row["text"])
            else:
                lists[row["list"]].append(row)
        self.situations = lists["situations"]
        self.first_names = list(first_names.values())
        self.places = [row["text"] for row in lists["towns"] + lists["businesses"]]
        self.brands = [row["text"] for row in lists["brands"]]


def message_request(material, rambling, rng):
    """How many words to write, and the request itself."""
    situation = rng.choice(material.situations)
    count = rng.randint(
        *weighted(prompts.RAMBLE_LENGTHS if rambling else prompts.MESSAGE_LENGTHS, rng)
    )
    names = rng.sample(rng.choice(material.first_names), 2)
    names += rng.sample(rng.choice(material.first_names), 1)
    if rambling:
        # Unused, but they keep later draws in the same order as for the other messages.
        rng.choice(prompts.MANNERS)
        if count > PARAGRAPH_WORDS:
            rng.random()
    subject = (
        f"What it is: {rng.choice(prompts.RAMBLE_KINDS)}."
        if rambling
        else f"Situation: {situation['text']}"
    )
    request = (
        f"Speaker: {situation['speaker']}. {subject}\nManner: {rng.choice(prompts.MANNERS)}.\n"
        f"Length: about {count} words. "
    )
    if rambling:
        split = count > RAMBLE_PARAGRAPH_WORDS and rng.random() < 0.25
        paragraphs = "Two or three paragraphs, split where the subject changes."
    else:
        split = count > PARAGRAPH_WORDS and rng.random() < 0.35
        paragraphs = "Two or more paragraphs, split where the subject changes."
    request += paragraphs if split else "One paragraph."
    request += " " + rng.choice(prompts.EXTRA_WISHES)
    if rng.random() < 0.72:
        request += (
            " Do not open with So, Okay, Well, Honestly, Hey, Look or a name; start straight in."
        )
    if rng.random() < 0.5:
        request += f" People, only if the message needs them: {', '.join(names)}."
    if rng.random() < 0.2:
        request += f" Place, only if it fits: {rng.choice(material.places)}."
    if rng.random() < 0.1:
        request += f" Mention {rng.choice(material.brands)}."
    return count, request


def slip_request(words, rng):
    """Which slips to add. Nearly half of the messages get a corrected detail with given words."""
    request = rng.choice(SHORT_SLIP_REQUESTS if words < SHORT else SLIP_REQUESTS)
    if rng.random() < 0.45:
        request = (
            "Add one corrected detail or a whole corrected phrase"
            if words < LONG
            else "Add two corrected details and one or two other slips"
        )
        request += f"; the correcting words are: {rng.choice(prompts.CORRECTING_WORDS)}"
        request += f" / {rng.choice(prompts.CORRECTING_WORDS)}." if words >= LONG else "."
    return request


class Job:
    """What one job asks: a user text for every row, below the same instructions and examples."""

    def __init__(self, rows, texts, field, system, examples=(), **settings):
        self.rows = rows
        self.texts = dict(zip((row["id"] for row in rows), texts))
        self.field = field
        self.system = system
        self.examples = examples
        self.settings = settings

    def chat(self, teacher, text):
        return teacher.chat(self.system, text, self.examples)


def marked(text):
    return "MESSAGE:\n" + text


def marked_examples(examples):
    return [(marked(message), answer) for message, answer in examples]


def write_job(args):
    material = Material(args.source)
    rng = random.Random(args.seed)
    kind = "t" if args.rambling else "w"
    rows, requests = [], []
    for i in range(args.count):
        words, request = message_request(material, args.rambling, rng)
        rows.append({"id": f"{kind}{args.seed}-{i:06d}", "words": words})
        requests.append(request)
    system = prompts.RAMBLE if args.rambling else prompts.WRITE
    examples = prompts.RAMBLE_EXAMPLES if args.rambling else ()
    return Job(rows, requests, "text", system, examples, max_tokens=700, temp=0.9)


def slip_job(args):
    rng = random.Random(args.seed)
    rows = picked_rows(args)
    texts = [f"{row['text']}\n\n({slip_request(row['words'], rng)})" for row in rows]
    return Job(rows, texts, "marked", prompts.SLIP, max_tokens=900, temp=0.8)


def edit_job(args):
    rows = picked_rows(args)
    texts = [marked(row["text"]) for row in rows]
    examples = marked_examples(prompts.EDIT_EXAMPLES)
    return Job(rows, texts, "polished", prompts.EDIT, examples, max_tokens=700, temp=0.2)


def punctuate_job(args):
    rows = picked_rows(args)
    if args.rambling:
        texts = [row["text"] for row in rows]
        system, examples = prompts.PUNCTUATE_RAMBLE, prompts.PUNCTUATE_RAMBLE_EXAMPLES
    else:
        texts = [marked(row["text"]) for row in rows]
        system, examples = prompts.PUNCTUATE, marked_examples(prompts.PUNCTUATE_EXAMPLES)
    return Job(rows, texts, "punctuated", system, examples, max_tokens=700, temp=0.1)


JOBS = {"write": write_job, "slip": slip_job, "edit": edit_job, "punctuate": punctuate_job}


def picked_rows(args):
    """The rows to work on, such as the first and third of every five."""
    rows = [
        row
        for i, row in enumerate(read_jsonl(args.source))
        if not args.take or i % args.take[0] in args.take[1:]
    ]
    for row in rows:
        row.setdefault("words", len(row["text"].split()))
    return rows


def main():
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument("job", choices=list(JOBS))
    parser.add_argument("teacher", help="folder or name of the teacher model")
    parser.add_argument(
        "source", help='for write, the rows of gen_situations.py. Otherwise rows with a "text"'
    )
    parser.add_argument("output", help="rows are added to the end, so a run can resume")
    parser.add_argument("--rambling", action="store_true")
    parser.add_argument("--seed", type=int, help="for write and slip")
    parser.add_argument("--count", type=int, help="for write, the messages to write")
    parser.add_argument(
        "--take",
        nargs="+",
        type=int,
        metavar="NUMBER",
        help="work on some rows only: 5 0 2 takes the first and third of every five",
    )
    args = parser.parse_args()
    if args.job in ("write", "slip") and args.seed is None:
        parser.error(f"{args.job} needs --seed")
    if args.job == "write" and args.count is None:
        parser.error("write needs --count")

    job = JOBS[args.job](args)
    done = finished_ids(args.output)
    rows = [row for row in job.rows if row["id"] not in done]
    teacher = Teacher(args.teacher)
    start = SharedStart(
        teacher, job.chat(teacher, "Alpha one."), job.chat(teacher, "Zebra two.")
    )
    started, group_size = time.time(), BATCH_SIZE * SORTED_BATCHES
    with open(args.output, "a", encoding="utf-8") as output:
        for i in range(0, len(rows), group_size):
            group = sorted(rows[i : i + group_size], key=lambda row: row["words"])
            answers = teacher.answer(
                [job.chat(teacher, job.texts[row["id"]]) for row in group],
                batch_size=BATCH_SIZE,
                prefill_batch_size=PREFILL_BATCH_SIZE,
                starts=[start] * len(group),
                top_p=0.95,
                **job.settings,
            )
            for row, answer in zip(group, answers):
                written = {**row, job.field: answer.strip()}
                output.write(json.dumps(written, ensure_ascii=False) + "\n")
            output.flush()
            print(f"{min(i + group_size, len(rows))}/{len(rows)} in {time.time() - started:.0f}s")


if __name__ == "__main__":
    main()
