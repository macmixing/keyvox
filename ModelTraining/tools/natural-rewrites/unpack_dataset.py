#!/usr/bin/env python3
"""Unpacks a dataset's .jsonl.xz files and checks them against its manifest."""
import argparse
import hashlib
import json
import lzma
from pathlib import Path

ROLES = ["system", "user", "assistant"]


def check_rows(name, content):
    lines = content.decode("utf-8").splitlines()
    for number, line in enumerate(lines, 1):
        messages = json.loads(line)["messages"]
        if [message["role"] for message in messages] != ROLES:
            raise SystemExit(f"{name}:{number} does not hold one system, user and assistant message")
        if not all(message["content"].strip() for message in messages):
            raise SystemExit(f"{name}:{number} holds an empty message")
    return len(lines)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("dataset", type=Path, help="folder with the .jsonl.xz files")
    parser.add_argument("manifest", type=Path, help="dataset_manifest.json of the run")
    parser.add_argument("output", type=Path, help="folder to unpack into")
    args = parser.parse_args()

    manifest = json.loads(args.manifest.read_text(encoding="utf-8"))
    for name, expected in manifest["files"].items():
        content = lzma.decompress((args.dataset / f"{name}.xz").read_bytes())
        if hashlib.sha256(content).hexdigest() != expected["sha256"]:
            raise SystemExit(f"{name} does not match the manifest's SHA-256")
        rows = check_rows(name, content)
        if rows != expected["rows"]:
            raise SystemExit(f"{name} holds {rows} rows, and the manifest says {expected['rows']}")
        path = args.output / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(content)
        print(f"{name}: {rows} rows")


if __name__ == "__main__":
    main()
