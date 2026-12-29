#!/usr/bin/env python3
"""Packs the finished messages, and leaves out the rows that no training set may hold.

These are rows with a blocked word or with an email address outside example.com and example.org.
unpack_messages.py turns the files back.
"""
import argparse
import hashlib
import json
from pathlib import Path

import blocked_words
from drop_addresses import holds_other_address
from row_pool import join_lines, split_lines, write_packed


def may_be_stored(line):
    texts = [value for value in json.loads(line).values() if isinstance(value, str)]
    return not any(
        blocked_words.holds_blocked_word(text) or holds_other_address(text) for text in texts
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="folder with .jsonl files")
    parser.add_argument("dataset", type=Path, help="folder with manifest.json to write to")
    parser.add_argument("--blocked-words", required=True, help="file with words no row may hold")
    args = parser.parse_args()
    blocked_words.load(args.blocked_words)

    manifest_path = args.dataset / "manifest.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    for path in sorted(args.source.glob("*.jsonl")):
        lines = split_lines(path.read_bytes())
        kept = [line for line in lines if may_be_stored(line)]
        content = join_lines(kept)
        write_packed(args.dataset / f"{path.name}.xz", content)
        manifest["files"][path.name] = {
            **manifest["files"].get(path.name, {}),
            "rows": len(kept),
            "left_out": len(lines) - len(kept),
            "sha256": hashlib.sha256(content).hexdigest(),
        }
        print(f"{path.name}: {len(kept)} rows, left out {len(lines) - len(kept)}")
    text = json.dumps(manifest, ensure_ascii=False, indent=2)
    manifest_path.write_text(text + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
