#!/usr/bin/env python3
"""A second teacher pass fixes only punctuation and capitals.

An answer is kept when its words are the same as before, and dropped otherwise.
"""
import argparse
import json
import os
import time

import teacher_prompts as prompts
from jsonl import read_jsonl
from message_rules import plain_words
from teacher import Teacher

BATCH_SIZE = 96


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("teacher", help="folder or name of the teacher model")
    parser.add_argument("source", help="messages written by gen_clean.py")
    parser.add_argument("output", help="rows are added to the end, so a run can resume")
    args = parser.parse_args()

    teacher = Teacher(args.teacher)
    done = set()
    if os.path.exists(args.output):
        done = {row["orig"] for row in read_jsonl(args.output)}
    messages = [row["clean"] for row in read_jsonl(args.source) if row["clean"] not in done]
    messages.sort(key=lambda text: len(text) // 200)

    kept = changed = 0
    started = time.time()
    with open(args.output, "a", encoding="utf-8") as output:
        for i in range(0, len(messages), BATCH_SIZE):
            batch = messages[i : i + BATCH_SIZE]
            chats = [teacher.chat(prompts.PROOFREADER, text) for text in batch]
            answers = teacher.answer(chats, 600, BATCH_SIZE, prefill_batch_size=16, temp=0)
            for text, answer in zip(batch, answers):
                answer = answer.strip()
                same_words = plain_words(answer) == plain_words(text)
                kept += same_words
                changed += same_words and answer != text
                row = {"orig": text, "clean": answer if same_words else None}
                output.write(json.dumps(row, ensure_ascii=False) + "\n")
            output.flush()
            finished = i + len(batch)
            rate = finished / (time.time() - started)
            print(
                f"{finished}/{len(messages)} kept {kept} changed {changed} {rate:.1f}/s", flush=True
            )
    print("DONE")


if __name__ == "__main__":
    main()
