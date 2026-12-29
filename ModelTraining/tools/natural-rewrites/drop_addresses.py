#!/usr/bin/env python3
"""Drops training rows that hold an email address outside example.com and example.org.

It finds written addresses and spoken ones, such as "name at domain dot com", in the dictation and
in the answer. Changing the domain instead would leave answers with a domain that was never dictated.
"""
import argparse
import re

from jsonl import read_jsonl, write_jsonl

# A dictation can lose the dots of the domain.
WRITTEN = re.compile(r"[\w.+%-]+@([\w-]+(?:\.[\w-]+)*)")
FILLER = re.compile(r"\b(?:um|uh|er)\b[.,]?\s*", re.I)
# A dictation can also break an address before its ending, or lose the last dot.
SPOKEN = re.compile(
    r"""(?:\bat\b|@)[\s.,]*
    (
        [\w-]+ (?:(?:\.|\s+dot\s+)[\w-]+)* (?:\.|\s+dot\s+) [a-z]{2,}
        | (?:[\w-]+(?:\.|\s+dot\s+))* [\w-]+ \s*\.\s+ (?:com|org|net|edu|gov)
        | (?:[\w-]+\s+){0,2} com
    )\b(?!@)""",
    re.I | re.X,
)
EXAMPLE_DOMAINS = {"example.com", "example.org"}


def domains(text):
    """The domain of every address in the text, written the usual way."""
    yield from WRITTEN.findall(text)
    for spoken in SPOKEN.findall(FILLER.sub("", text)):
        domain = re.sub(r"\s+dot\s+|[\s.]+", ".", spoken, flags=re.I)
        # "At www." always leads to a website.
        if not domain.lower().startswith("www."):
            yield domain


def holds_other_address(text):
    return any(
        ".".join(domain.lower().split(".")[-2:]) not in EXAMPLE_DOMAINS for domain in domains(text)
    )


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
