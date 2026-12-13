"""Additional English documents. Keep article and user-turn boundaries intact."""
from collections import Counter
from contextlib import ExitStack
import gzip
import hashlib
import tempfile
import json
import re

import pyarrow.parquet as parquet

from pins import PINS, SOURCES

QUOTED = re.compile(r'["“”«»]|(?<!\w)[‘\'].*?[’\'](?!\w)', re.S)


def news():
    articles = parquet.read_table(SOURCES / "wikinews", columns=["url", "text"]).to_pylist()
    # Repeated site notices, syndicated paragraphs and mirrors supply no frequency evidence.
    repeated = Counter(line.strip() for row in articles for line in row["text"].splitlines())
    for row in articles:
        for index, paragraph in enumerate(row["text"].splitlines()):
            text = paragraph.strip()
            if text and repeated[text] == 1 and not QUOTED.search(text):
                yield "wikinews", f'{row["url"]}#{index}', text


def clean_turn(turn):
    if (turn["role"] not in {"user", "assistant"} or turn["language"] != "English"
            or turn["toxic"] is not False or turn["redacted"] is not False):
        return None
    text = (turn["content"] or "").strip()
    return text if clean_prose(text) else None


def clean_prose(text):
    # The sentence tokenizer can merge malformed sentences. Check every
    # terminal mark in the original turn, including across line boundaries.
    if not text or not text[0].isupper() or text[-1] not in ".?!" or QUOTED.search(text):
        return False
    if re.search(r"[.,?!:;]{2,}|\s[.,?!:;]|[.?!][A-Za-z]", text):
        return False
    return all(match[1].isupper() for match in re.finditer(r"[.?!]\s+(\S)", text))


def chat_turns():
    pin, = (source for source in PINS if source["id"] == "wildchat")
    fields = ["content", "role", "language", "redacted", "toxic", "turn_identifier"]
    columns = ["conversation_hash"] + ["conversation.list.element." + f for f in fields]
    for filename in sorted(pin["shards"]):
        source = parquet.ParquetFile(SOURCES / "wildchat" / filename)
        for batch in source.iter_batches(columns=columns, batch_size=512):
            for row in batch.to_pylist():
                for turn in row["conversation"]:
                    text = clean_turn(turn)
                    if not text:
                        continue
                    yield "wildchat", f'{row["conversation_hash"]}/{turn["turn_identifier"]}', text


def books():
    """Hash-distribute all training splits before applying the word-share ceiling."""
    with ExitStack() as stack:
        bins = [stack.enter_context(tempfile.TemporaryFile(mode="w+")) for _ in range(64)]
        for name in ("libriheavy-small", "libriheavy", "libriheavy-large"):
            with gzip.open(SOURCES / name) as rows:
                for line in rows:
                    for section in json.loads(line)["supervisions"]:
                        # Only texts[0] is the original book. Never use the ASR hypothesis.
                        text = section["custom"]["texts"][0].strip()
                        if section["language"] != "English" or not text.lstrip("‘“\"'(")[:1].isupper():
                            continue
                        identifier = section["id"]
                        bucket = hashlib.sha256(identifier.encode()).digest()[0] % len(bins)
                        print(json.dumps((identifier, text)), file=bins[bucket])
        for bucket in bins:
            bucket.seek(0)
            for line in bucket:
                identifier, text = json.loads(line)
                yield "libriheavy", identifier, text
