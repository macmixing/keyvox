#!/usr/bin/env python3
"""The teacher writes a spoken version and a light copyedit of every message.

build.py checks both before they are used.
"""
import argparse
import json
import os
import random
import time

import teacher_prompts as prompts
from jsonl import read_jsonl
from teacher import Teacher

BATCH_SIZE = 64


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("teacher", help="folder or name of the teacher model")
    parser.add_argument("source", help="messages written by gen_proof.py")
    parser.add_argument("output", help="rows are added to the end, so a run can resume")
    parser.add_argument("seed", type=int)
    args = parser.parse_args()

    rng = random.Random(args.seed)
    teacher = Teacher(args.teacher)
    done = set()
    if os.path.exists(args.output):
        done = {row["clean"] for row in read_jsonl(args.output)}
    messages = dict.fromkeys(row["clean"] for row in read_jsonl(args.source) if row["clean"])
    rows = [{"clean": text} for text in messages if text not in done]
    rows.sort(key=lambda row: len(row["clean"]) // 200)

    started = time.time()
    with open(args.output, "a", encoding="utf-8") as output:
        for i in range(0, len(rows), BATCH_SIZE):
            batch = rows[i : i + BATCH_SIZE]
            chats, targets = [], []  # Each target is the row and the version its answer goes to.
            for row in batch:
                if len(row["clean"].split()) >= 4 and rng.random() < 0.8:
                    change = rng.choice(prompts.SPOKEN_CHANGES)
                    system = prompts.SPOKEN_VERSION.replace("{mix}", change)
                    chats.append(teacher.chat(system, row["clean"]))
                    targets.append((row, "spoken"))
                chats.append(teacher.chat(prompts.POLISHED_VERSION, row["clean"]))
                targets.append((row, "polished"))
            answers = teacher.answer(
                chats, [700] * len(chats), BATCH_SIZE, prefill_batch_size=8, temp=0.4, top_p=0.95
            )
            for (row, version), answer in zip(targets, answers):
                row[version] = answer.strip()
            for row in batch:
                output.write(json.dumps(row, ensure_ascii=False) + "\n")
            output.flush()
            if (i // BATCH_SIZE) % 5 == 0:
                finished = i + len(batch)
                rate = finished / (time.time() - started)
                print(f"{finished}/{len(rows)} {rate:.1f}/s", flush=True)
    print("DONE")


if __name__ == "__main__":
    main()
