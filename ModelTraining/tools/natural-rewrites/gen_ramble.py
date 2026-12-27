#!/usr/bin/env python3
"""The teacher says finished messages the way a person rambles while still finding the words.

Writes the same rows as sayrows.py, for say.py to read aloud.
"""
import argparse
import json
import random
import time

import teacher_prompts as prompts
from jsonl import read_jsonl
from message_rules import message_key
from teacher import Teacher

BATCH_SIZE = 64


def recording(row_id, message, answer):
    """The row of one message, or None when the answer is too short or too long to read aloud."""
    said = answer.strip().replace("’", "'").replace("\n", " ")
    if not 6 <= len(said.split()) <= 260:
        return None
    return {
        "id": row_id,
        "messages": [message_key(message)],
        "say": said,
        "casual": message,
        "polished": None,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("teacher", help="folder or name of the teacher model")
    parser.add_argument("sources", nargs="+", help='rows with a "clean" message')
    parser.add_argument("--output", required=True)
    parser.add_argument("--seed", type=int, required=True)
    parser.add_argument("--count", type=int, required=True, help="most messages to use")
    args = parser.parse_args()

    rng = random.Random(args.seed)
    teacher = Teacher(args.teacher)
    messages = list(
        dict.fromkeys(
            row["clean"] for path in args.sources for row in read_jsonl(path) if row.get("clean")
        )
    )
    messages = [text for text in messages if 14 <= len(text.split()) <= 130 and "\n" not in text]
    rng.shuffle(messages)
    messages = messages[: args.count]
    messages.sort(key=lambda text: len(text) // 200)

    started = time.time()
    with open(args.output, "w", encoding="utf-8") as output:
        for i in range(0, len(messages), BATCH_SIZE):
            batch = messages[i : i + BATCH_SIZE]
            chats = []
            for text in batch:
                habits = " ".join(rng.sample(prompts.RAMBLE_HABITS, rng.choice([1, 2, 2])))
                system = prompts.RAMBLING_VERSION.replace("{habits}", habits)
                chats.append(teacher.chat(system, text))
            answers = teacher.answer(
                chats, 500, BATCH_SIZE, prefill_batch_size=8, temp=0.8, top_p=0.95
            )
            for number, (text, answer) in enumerate(zip(batch, answers), i):
                row = recording(f"r{args.seed}-{number:05d}", text, answer)
                if row:
                    output.write(json.dumps(row, ensure_ascii=False) + "\n")
            output.flush()
            finished = i + len(batch)
            rate = finished / (time.time() - started)
            print(f"{finished}/{len(messages)} {rate:.1f}/s", flush=True)
    print("DONE")


if __name__ == "__main__":
    main()
