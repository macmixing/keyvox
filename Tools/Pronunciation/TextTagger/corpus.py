"""Produce reusable cased English windows with source and document identity."""
import ast
import bz2
from collections import Counter
import gzip
import json
import re
import subprocess
import tempfile

from supplements import books, news, user_turns
from pins import HERE, SOURCES, WORK
from inputs import excluded
from leakage import ReferenceIndex, references, tokens

UNSAFE = re.compile(r"https?://|www\.|\w+@|\w+\.\w{2,}\b|[`{}<>|#*_~\\\[\]]|^\s*(?:[-+>]|\d+[.)])\s", re.I | re.M)
END = re.compile(r"""[.!?]["'”’)]*$""")
BAD_LABELS = {"spam", "lang_mismatch", "pii", "not_appropriate", "hate_speech", "toxicity"}


def contains_code(text):
    # Preserve document lines for this check. Markup fences are not required.
    if re.search(r"\w\(|=|\t|^ {4}", text, re.M):
        return True
    for line in text.splitlines():
        if not line.strip() or (line.endswith((".", "?", "!")) and "(" not in line):
            continue
        try:
            nodes = ast.parse(line.strip()).body
        except (MemoryError, RecursionError):
            return True
        except (SyntaxError, ValueError):
            continue
        if any(not isinstance(node, ast.Expr) or isinstance(node.value, ast.Call)
               for node in nodes):
            return True
    return False


def messages():
    with gzip.open(SOURCES / "oasst2") as rows:
        for line in rows:
            row = json.loads(line)
            yield "oasst2", row, {k: v["value"] for k, v in (row["labels"] or {}).items()}


def documents():
    with bz2.open(SOURCES / "tatoeba", "rt") as rows:
        for line in rows:
            identifier, language, text = line.rstrip("\n").split("\t", 2)
            if language == "eng":
                yield "tatoeba", identifier, text
    seen = set()
    for source, row, labels in messages():
        if row["message_id"] in seen:
            continue
        seen.add(row["message_id"])
        if (row["lang"] == "en" and row["review_result"] and not row["deleted"]
                and not row["synthetic"] and not any(labels.get(k, 0) for k in BAD_LABELS)):
            yield source, row["message_id"], row["text"]
    yield from news()
    yield from user_turns()
    yield from books()


def windows(sentences):
    current = []
    size = 0
    for sentence in sentences:
        length = len(tokens(sentence))
        if not END.search(sentence) or not length:
            return
        if sentence.islower() or sentence.isupper() or length > 180:
            return
        if size + length > 180 or len(current) == 8:
            if size >= 5:
                yield " ".join(current)
            size, current = 0, []
        current.append(sentence)
        size += length
    if size >= 5:
        yield " ".join(current)


def build(panel):
    blocked = ReferenceIndex(references(panel))
    counts = Counter()
    word_counts = Counter()
    seen = set()
    pending = WORK / "windows.pending"
    with tempfile.TemporaryDirectory() as tmp:
        binary = tmp + "/english"
        subprocess.run(["xcrun", "swiftc", "-O", HERE / "EnglishWindows.swift", "-o", binary],
                       check=True)
        with tempfile.TemporaryFile(mode="w+") as raw:
            for source, identifier, text in documents():
                if not UNSAFE.search(text) and END.search(text.strip()) and not contains_code(text):
                    print(source, identifier, " ".join(text.split()), sep="\t", file=raw)
            raw.seek(0)
            with subprocess.Popen([binary], stdin=raw, stdout=subprocess.PIPE, text=True) as proc, \
                    pending.open("w") as output:
                for line in proc.stdout:
                    source, identifier, *sentences = line.rstrip().split("\t")
                    for text in windows(sentences):
                        seq = tokens(text)
                        if seq in seen or any(map(excluded, seq)) or blocked.overlaps(seq):
                            continue
                        # Book text is last. Limit its share of retained words to 15%.
                        if source == "libriheavy" and 100 * (word_counts[source] + len(seq)) > 15 * (word_counts.total() + len(seq)):
                            continue
                        word_counts[source] += len(seq)
                        seen.add(seq)
                        counts[source] += 1
                        print(json.dumps(dict(source=source, id=identifier, text=text),
                                         ensure_ascii=False), file=output)
                if proc.wait():
                    raise RuntimeError("Language check failed")
    pending.replace(WORK / "windows.jsonl")
    print(counts, word_counts)


if __name__ == "__main__":
    import sys
    from pathlib import Path
    build(Path(sys.argv[1]))
