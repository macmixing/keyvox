"""Produce reusable cased English windows with source and document identity."""
import ast
import bz2
from collections import Counter
from itertools import chain, islice
import gzip
import hashlib
import json
import re
import subprocess
import tempfile

from wikinews import archive_articles
from supplements import books, chat_turns, clean_prose, news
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


def messages(source):
    with gzip.open(SOURCES / source) as rows:
        for line in rows:
            row = json.loads(line)
            yield source, row, {k: v["value"] for k, v in (row["labels"] or {}).items()}


def documents():
    with bz2.open(SOURCES / "tatoeba-full", "rt") as rows:
        for line in rows:
            identifier, language, text = line.rstrip("\n").split("\t", 2)
            if language == "eng":
                yield "tatoeba", identifier, text
    seen = set()
    for source, row, labels in chain(messages("oasst2"), messages("oasst1")):
        if row["message_id"] in seen:
            continue
        seen.add(row["message_id"])
        if (row["lang"] == "en" and row.get("review_result") and not row["deleted"]
                and not row["synthetic"] and not any(labels.get(k, 0) for k in BAD_LABELS)):
            yield source, row["message_id"], row["text"]
    yield from news()
    yield from archive_articles()
    yield from chat_turns()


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


def prepared(documents):
    for source, identifier, text in documents:
        if not UNSAFE.search(text) and END.search(text.strip()) and not contains_code(text):
            yield source, identifier, " ".join(text.split())


def filtered(binary, documents):
    inputs = prepared(documents)
    while True:
        with tempfile.TemporaryFile(mode="w+") as raw:
            for row in islice(inputs, 32768):
                print(*row, sep="\t", file=raw)
            if not raw.tell():
                return
            raw.seek(0)
            result = subprocess.run([binary], stdin=raw, stdout=subprocess.PIPE, text=True, check=True)
            for line in result.stdout.split("\n"):
                if not line:
                    continue
                source, identifier, *sentences = line.split("\t")
                if source == "wildchat" and any(not s[:1].isupper() or not END.search(s)
                                                or s.isupper() or s.islower() for s in sentences):
                    continue
                for text in windows(sentences):
                    yield source, identifier, text


def combine(panel, documents, output):
    blocked = ReferenceIndex(references(panel))
    counts, word_counts = Counter(), Counter()
    seen = set()
    for source, identifier, text in documents:
        # Joining adjacent lines can reveal a quote spanning a line break.
        if source == "wildchat" and not clean_prose(text):
            continue
        if source == "libriheavy":
            remaining = (word_counts.total() - word_counts[source]) * 15 // 85 - word_counts[source]
            if remaining < 5:
                break
        seq = tokens(text)
        if source == "libriheavy" and len(seq) > remaining:
            continue
        fingerprint = hashlib.sha256(" ".join(seq).encode()).digest()
        if fingerprint in seen or any(map(excluded, seq)) or blocked.overlaps(seq):
            continue
        seen.add(fingerprint)
        word_counts[source] += len(seq)
        counts[source] += 1
        print(json.dumps(dict(source=source, id=identifier, text=text), ensure_ascii=False), file=output)
    print(counts, word_counts, flush=True)


def build(panel):
    pending = WORK / "windows.pending"
    with tempfile.TemporaryDirectory() as tmp, pending.open("w") as output:
        binary = tmp + "/english"
        subprocess.run(["xcrun", "swiftc", "-O", HERE / "EnglishWindows.swift", "-o", binary],
                       check=True)
        combine(panel, chain(filtered(binary, documents()), filtered(binary, books())), output)
    pending.replace(WORK / "windows.jsonl")


if __name__ == "__main__":
    import sys
    from pathlib import Path
    build(Path(sys.argv[1]))
