#!/usr/bin/env python3
"""The teacher writes messages that practice one spot each.

Some repeat a swear word on purpose, and some hold an amount in a list or as a rate.
"""
import argparse
import json
import random
import time

import teacher_prompts as prompts
from teacher import Teacher

BATCH_SIZE = 192
SWEARING_KINDS = {"echo", "curse", "swear"}


def request(kind, rng):
    """The system and user message for one message of a kind."""
    details = {
        "speaker": rng.choice(prompts.FEELING_SPEAKERS),
        "reader": rng.choice(prompts.FEELING_READERS),
        "length": rng.choice(prompts.SPOT_LENGTHS),
    }
    if kind in SWEARING_KINDS:
        details["mood"] = rng.choice(prompts.MOODS)
        details["topic"] = rng.choice(prompts.FEELING_TOPICS)
    if kind in ("echo", "swear"):
        details["word"] = rng.choice(prompts.SPOT_SWEAR_WORDS)
    elif kind == "curse":
        details["expression"] = rng.choice(prompts.SPOT_EXPRESSIONS)
    else:
        details["unit"] = rng.choice(prompts.SPOT_UNITS)
    if kind == "list":
        details["other_unit"] = rng.choice(prompts.SPOT_UNITS)
    system = prompts.SPOT_WRITER + (prompts.SPOT_SWEARING if kind in SWEARING_KINDS else "")
    return system, prompts.SPOT_REQUESTS[kind].format(**details)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("teacher", help="folder or name of the teacher model")
    parser.add_argument("output")
    parser.add_argument("seed", type=int)
    parser.add_argument("count", type=int, help="messages to write of each kind")
    parser.add_argument("kinds", nargs="+", choices=list(prompts.SPOT_REQUESTS))
    args = parser.parse_args()

    rng = random.Random(args.seed)
    teacher = Teacher(args.teacher)
    requests = [(kind, *request(kind, rng)) for kind in args.kinds for _ in range(args.count)]
    started = time.time()
    with open(args.output, "w", encoding="utf-8") as output:
        for i in range(0, len(requests), BATCH_SIZE):
            batch = requests[i : i + BATCH_SIZE]
            chats = [teacher.chat(system, user) for _, system, user in batch]
            answers = teacher.answer(
                chats, 220, batch_size=96, prefill_batch_size=8, temp=1.0, top_p=0.95
            )
            for (kind, _, _), answer in zip(batch, answers):
                row = {"kind": kind, "clean": answer.strip().replace("’", "'")}
                output.write(json.dumps(row, ensure_ascii=False) + "\n")
            output.flush()
            print(f"{i + len(batch)}/{len(requests)} {time.time() - started:.0f}s", flush=True)
    print("DONE")


if __name__ == "__main__":
    main()
