#!/usr/bin/env python3
"""Rebuilds the .jsonl files of a packed dataset and checks them against its manifest."""
import argparse
import hashlib
import json
import lzma
from pathlib import Path

from row_pool import POOL, join_lines, order_name, read_order, split_lines

ROLES = ["system", "user", "assistant"]


def check_rows(name, lines):
    for number, line in enumerate(lines, 1):
        messages = json.loads(line)["messages"]
        if [message["role"] for message in messages] != ROLES:
            raise SystemExit(f"{name}:{number} does not hold one system, user and assistant message")
        if not all(message["content"].strip() for message in messages):
            raise SystemExit(f"{name}:{number} holds an empty message")


def check_content(name, content, rows, expected):
    if hashlib.sha256(content).hexdigest() != expected["sha256"]:
        raise SystemExit(f"{name} does not match the manifest's SHA-256")
    if rows != expected["rows"]:
        raise SystemExit(f"{name} holds {rows} rows, and the manifest says {expected['rows']}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("dataset", type=Path, help="folder with the .xz files")
    parser.add_argument("manifest", type=Path, help="dataset_manifest.json of the run")
    parser.add_argument("output", type=Path, help="folder to unpack into")
    parser.add_argument(
        "--parts", nargs="*", default=[], help="only these parts, such as round-c. All by default"
    )
    args = parser.parse_args()

    manifest = json.loads(args.manifest.read_text(encoding="utf-8"))
    pool = lzma.decompress((args.dataset / POOL).read_bytes())
    pool_lines = split_lines(pool)
    check_content(POOL, pool, len(pool_lines), manifest["different_rows"])
    check_rows(POOL, pool_lines)
    for name, expected in manifest["files"].items():
        if args.parts and Path(name).parent.name not in args.parts:
            continue
        lines = [pool_lines[number] for number in read_order(args.dataset / order_name(name))]
        content = join_lines(lines)
        check_content(name, content, len(lines), expected)
        path = args.output / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(content)
        print(f"{name}: {len(lines)} rows")


if __name__ == "__main__":
    main()
