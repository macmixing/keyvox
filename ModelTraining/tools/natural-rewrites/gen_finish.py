#!/usr/bin/env python3
"""The teacher writes the ready-to-send Casual and Polished versions of a dictation.

It sees only what the dictation model wrote down, as the adapter will, so it cannot use anything
that was not there.
"""
import argparse
import json
import os
import time

import teacher_prompts as prompts
from jsonl import read_jsonl
from teacher import SharedStart, Teacher

BATCH_SIZE = 384
INSTRUCTIONS = {
    "casual": (prompts.FINISHED_CASUAL, prompts.FINISHED_CASUAL_EXAMPLES),
    "polished": (prompts.FINISHED_POLISHED, prompts.FINISHED_POLISHED_EXAMPLES),
}


def finishing_chat(teacher, style, dictated):
    system, examples = INSTRUCTIONS[style]
    examples = [("DICTATION:\n" + said, answer) for said, answer in examples]
    return teacher.chat(system, "DICTATION:\n" + dictated, examples)


def finished_ids(path):
    """The rows an earlier run finished. A row that was cut off is removed from the file."""
    if not os.path.exists(path):
        return set()
    with open(path, encoding="utf-8") as handle:
        lines = [line for line in handle if line.endswith("\n")]
    with open(path, "w", encoding="utf-8") as handle:
        handle.writelines(lines)
    return {json.loads(line)["id"] for line in lines}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("teacher", help="folder or name of the teacher model")
    parser.add_argument(
        "source",
        help='rows with the "base" text of the app\'s dictation cleanup. A row\'s "want" names '
        "the styles to write",
    )
    parser.add_argument("output", help="rows are added to the end, so a run can resume")
    parser.add_argument(
        "--styles",
        nargs="+",
        choices=list(INSTRUCTIONS),
        default=list(INSTRUCTIONS),
        help='the styles for rows without "want"',
    )
    args = parser.parse_args()

    teacher = Teacher(args.teacher)
    done = finished_ids(args.output)
    rows = [row for row in read_jsonl(args.source) if row["id"] not in done]
    jobs = [(row, style) for row in rows for style in row.get("want", args.styles)]
    jobs.sort(key=lambda job: (len(job[0]["base"]) // 160, job[1]))
    starts = {
        style: SharedStart(
            teacher,
            finishing_chat(teacher, style, "Alpha one."),
            finishing_chat(teacher, style, "Zebra two."),
        )
        for style in sorted({style for _, style in jobs})
    }
    left = {row["id"]: 0 for row in rows}
    for row, _ in jobs:
        left[row["id"]] += 1

    started = time.time()
    with open(args.output, "a", encoding="utf-8") as output:
        for i in range(0, len(jobs), BATCH_SIZE):
            batch = jobs[i : i + BATCH_SIZE]
            answers = teacher.answer(
                [finishing_chat(teacher, style, row["base"]) for row, style in batch],
                600,
                batch_size=96,
                prefill_batch_size=16,
                starts=[starts[style] for _, style in batch],
                temp=0.2,
            )
            for (row, style), answer in zip(batch, answers):
                row[style] = answer.strip()
                left[row["id"]] -= 1
                if not left[row["id"]]:
                    finished = {key: value for key, value in row.items() if key != "want"}
                    output.write(json.dumps(finished, ensure_ascii=False) + "\n")
            output.flush()
            count = i + len(batch)
            print(f"{count}/{len(jobs)} {count / (time.time() - started):.1f}/s", flush=True)
    print("DONE")


if __name__ == "__main__":
    main()
