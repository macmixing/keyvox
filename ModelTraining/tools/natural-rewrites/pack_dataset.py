#!/usr/bin/env python3
"""Packs a dataset's .jsonl files and writes their row counts and SHA-256 to its manifest.

The rounds share most of their rows, so every different row is stored once in rows.jsonl.xz. Each
file becomes a list of row numbers in its own order. unpack_dataset.py turns them back.
"""
import argparse
import hashlib
import json
from pathlib import Path

from row_pool import POOL, join_lines, order_name, split_lines, write_order, write_packed


def described(content, rows):
    return {"rows": rows, "sha256": hashlib.sha256(content).hexdigest()}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="folder with <part>/<train or valid>.jsonl")
    parser.add_argument("dataset", type=Path, help="folder to write the packed files to")
    parser.add_argument("manifest", type=Path, help="dataset_manifest.json to update")
    args = parser.parse_args()

    manifest = json.loads(args.manifest.read_text(encoding="utf-8"))
    row_numbers = {}
    files = {}
    for path in sorted(args.source.glob("*/*.jsonl")):
        name = path.relative_to(args.source).as_posix()
        content = path.read_bytes()
        lines = split_lines(content)
        if join_lines(lines) != content:
            raise SystemExit(f"{name} does not end with one line feed")
        numbers = [row_numbers.setdefault(line, len(row_numbers)) for line in lines]
        write_order(args.dataset / order_name(name), numbers)
        files[name] = {**manifest["files"].get(name, {}), **described(content, len(lines))}
        print(f"{name}: {len(lines)} rows")

    pool = join_lines(row_numbers)
    write_packed(args.dataset / POOL, pool)
    manifest["different_rows"] = described(pool, len(row_numbers))
    manifest["files"] = files
    text = json.dumps(manifest, ensure_ascii=False, indent=2)
    args.manifest.write_text(text + "\n", encoding="utf-8")
    print(f"{POOL}: {len(row_numbers)} different rows")


if __name__ == "__main__":
    main()
