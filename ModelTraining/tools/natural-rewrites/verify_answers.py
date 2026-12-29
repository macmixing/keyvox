#!/usr/bin/env python3
"""The teacher reads every finished answer a second time, next to its dictation.

Writes one [id, style, verdict] line for each answer. Any verdict but OK is a rejection.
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
    parser.add_argument("pairs", help="rows written by check_answers.py")
    parser.add_argument("output")
    args = parser.parse_args()

    answers = [
        (row["id"], style, row["base"], row[style])
        for row in read_jsonl(args.pairs)
        for style in ("casual", "polished")
        if row.get(style) and row.get("fixed") != style
    ]
    teacher = Teacher(args.teacher)
    pairs = [(dictated, answer) for _, _, dictated, answer in answers]
    with open(args.output, "w", encoding="utf-8") as output:
        for place, verdict in verdicts(teacher, prompts.ANSWER_READER, pairs):
            row_id, style, _, _ = answers[place]
            output.write(json.dumps([row_id, style, verdict]) + "\n")
    print("DONE")


if __name__ == "__main__":
    main()
