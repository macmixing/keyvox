#!/usr/bin/env python3
"""The teacher checks what an adapter wrote against the dictation it was given.

Writes one ["<file>|<id>", verdict] line for each rewrite. A rewrite that changed nothing is OK, and
one that appears several times is read once.
"""
import argparse
import json

import teacher_prompts as prompts
from jsonl import read_jsonl
from second_reading import verdicts
from teacher import Teacher


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("teacher", help="folder or name of the teacher model")
    parser.add_argument("output")
    parser.add_argument(
        "rewrites", nargs="+", help='rows with the "base" text and the "final" one of the adapter'
    )
    args = parser.parse_args()

    unchanged, names = [], {}
    for path in args.rewrites:
        for row in read_jsonl(path):
            name = f"{path}|{row['id']}"
            if row["base"].strip() == row["final"].strip():
                unchanged.append(name)
            else:
                names.setdefault((row["base"], row["final"]), []).append(name)

    teacher = Teacher(args.teacher)
    pairs = list(names)
    with open(args.output, "w", encoding="utf-8") as output:
        for name in unchanged:
            output.write(json.dumps([name, "OK"]) + "\n")
        for place, verdict in verdicts(teacher, prompts.REWRITE_READER, pairs):
            for name in names[pairs[place]]:
                output.write(json.dumps([name, verdict]) + "\n")
    print("DONE")


if __name__ == "__main__":
    main()
