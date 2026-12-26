#!/usr/bin/env python3
"""Drops training rows that hold a written email address outside example.com and example.org.

Changing the domain instead would leave answers with a domain that was never dictated.
"""
import argparse
import re

from jsonl import read_jsonl, write_jsonl

ADDRESS = re.compile(r"[\w.+%-]+@([\w-]+(?:\.[\w-]+)+)")
EXAMPLE_DOMAINS = {"example.com", "example.org"}


def holds_other_address(text):
    return any(domain.lower() not in EXAMPLE_DOMAINS for domain in ADDRESS.findall(text))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", help="training or validation rows")
    parser.add_argument("output", help="rows to write, which may be the source")
    args = parser.parse_args()

    rows = read_jsonl(args.source)
    kept = [
        row
        for row in rows
        if not any(holds_other_address(message["content"]) for message in row["messages"])
    ]
    write_jsonl(args.output, kept)
    print(len(rows), "rows, dropped", len(rows) - len(kept))


if __name__ == "__main__":
    main()
