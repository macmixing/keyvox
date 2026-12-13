"""Additional English documents. Keep article and user-turn boundaries intact."""
from collections import Counter
import gzip
import json
import re

import pyarrow.parquet as parquet

from inputs import words
from pins import PINS, SOURCES

QUOTED = re.compile(r'["“”«»]|(?<!\w)[‘\'].*?[’\'](?!\w)')


def news():
    articles = parquet.read_table(SOURCES / "wikinews", columns=["url", "text"]).to_pylist()
    # Repeated site notices, syndicated paragraphs and mirrors supply no frequency evidence.
    repeated = Counter(line.strip() for row in articles for line in row["text"].splitlines())
    for row in articles:
        for index, paragraph in enumerate(row["text"].splitlines()):
            text = paragraph.strip()
            if text and repeated[text] == 1 and not QUOTED.search(text):
                yield "wikinews", f'{row["url"]}#{index}', text


def user_turns():
    pin, = (source for source in PINS if source["id"] == "wildchat")
    fields = ["content", "role", "language", "redacted", "toxic", "turn_identifier"]
    columns = ["conversation_hash"] + ["conversation.list.element." + f for f in fields]
    for filename in sorted(pin["shards"]):
        source = parquet.ParquetFile(SOURCES / "wildchat" / filename)
        for batch in source.iter_batches(columns=columns, batch_size=512):
            for row in batch.to_pylist():
                for turn in row["conversation"]:
                    if (turn["role"] != "user" or turn["language"] != "English"
                            or turn["toxic"] is not False or turn["redacted"] is not False):
                        continue
                    text = (turn["content"] or "").strip()
                    if (not text or not text[0].isupper() or text[-1] not in ".?!"
                            or "\n" in text or QUOTED.search(text) or not 5 <= len(words(text)) <= 180):
                        continue
                    yield "wildchat", f'{row["conversation_hash"]}/{turn["turn_identifier"]}', text


def books():
    # Only the first field is from the original book. The other is ASR output.
    with gzip.open(SOURCES / "libriheavy") as rows:
        for line in rows:
            for section in json.loads(line)["supervisions"]:
                text = section["custom"]["texts"][0].strip()
                if section["language"] == "English" and text and text.lstrip("‘“\"'(")[:1].isupper():
                    yield "libriheavy", section["id"], text
