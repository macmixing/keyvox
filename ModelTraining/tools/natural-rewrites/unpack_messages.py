#!/usr/bin/env python3
"""Unpacks the files of pack_messages.py and checks them against their manifest."""
import argparse
import hashlib
import json
import lzma
from pathlib import Path

from row_pool import split_lines


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("dataset", type=Path, help="folder with manifest.json")
    parser.add_argument("output", type=Path, help="folder to unpack into")
    args = parser.parse_args()

    manifest = json.loads((args.dataset / "manifest.json").read_text(encoding="utf-8"))
    args.output.mkdir(parents=True, exist_ok=True)
    for name, expected in manifest["files"].items():
        content = lzma.decompress((args.dataset / f"{name}.xz").read_bytes())
        if hashlib.sha256(content).hexdigest() != expected["sha256"]:
            raise SystemExit(f"{name} does not match the manifest's SHA-256")
        rows = len(split_lines(content))
        if rows != expected["rows"]:
            raise SystemExit(f"{name} holds {rows} rows, and the manifest says {expected['rows']}")
        (args.output / name).write_bytes(content)
        print(f"{name}: {rows} rows")


if __name__ == "__main__":
    main()
