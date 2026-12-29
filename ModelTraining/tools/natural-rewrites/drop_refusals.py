#!/usr/bin/env python3
"""Drops the rows where the teacher wrote about its own rules instead of writing a message."""
import argparse

from jsonl import read_jsonl, write_jsonl
from row_filters import talks_about_its_rules


def row_text(row):
    if "messages" in row:
        return " ".join(message["content"] for message in row["messages"][1:])
    return row.get("clean", "")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", help='training rows, or rows with a "clean" message')
    parser.add_argument("output", help="rows to write, which may be the source")
    args = parser.parse_args()

    rows = read_jsonl(args.source)
    kept = [row for row in rows if not talks_about_its_rules(row_text(row))]
    write_jsonl(args.output, kept)
    print(len(rows), "rows, dropped", len(rows) - len(kept))


if __name__ == "__main__":
    main()
