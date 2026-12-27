#!/usr/bin/env python3
"""The teacher writes finished messages with strong feelings and ordinary swearing.

sayrows.py and gen_ramble.py turn them into what is read aloud.
"""
import argparse
import json
import random
import time

import teacher_prompts as prompts
from teacher import Teacher

BATCH_SIZE = 96


def request(rng):
    return (
        f"Write a message of {rng.choice(prompts.FEELING_LENGTHS)} "
        f"from {rng.choice(prompts.FEELING_SPEAKERS)} to {rng.choice(prompts.FEELING_READERS)}. "
        f"The mood is {rng.choice(prompts.MOODS)}. "
        f"It is about {rng.choice(prompts.FEELING_TOPICS)}. Include one concrete detail."
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("teacher", help="folder or name of the teacher model")
    parser.add_argument("output")
    parser.add_argument("seed", type=int)
    parser.add_argument("count", type=int, help="messages to write")
    args = parser.parse_args()

    rng = random.Random(args.seed)
    teacher = Teacher(args.teacher)
    requests = [request(rng) for _ in range(args.count)]
    started = time.time()
    with open(args.output, "w", encoding="utf-8") as output:
        for i in range(0, len(requests), BATCH_SIZE):
            chats = [
                teacher.chat(prompts.FEELING_WRITER, text) for text in requests[i : i + BATCH_SIZE]
            ]
            answers = teacher.answer(
                chats, 300, BATCH_SIZE, prefill_batch_size=8, temp=1.0, top_p=0.95
            )
            for answer in answers:
                row = {"clean": answer.strip().replace("’", "'")}
                output.write(json.dumps(row, ensure_ascii=False) + "\n")
            output.flush()
            print(f"{i + len(chats)}/{len(requests)} {time.time() - started:.0f}s", flush=True)
    print("DONE")


if __name__ == "__main__":
    main()
