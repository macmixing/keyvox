"""Read published English articles beyond the original Wikinews snapshot."""
import bz2
import re
from urllib.parse import unquote
from xml.etree.ElementTree import iterparse

import pyarrow.parquet as parquet

from pins import SOURCES
from supplements import QUOTED

# Only plain article links and the Wikipedia link template expose prose.
# Reject namespaces (including embedded files), other templates and quotes.
LINK = re.compile(r"\[\[([^\[\]:|]+)(?:\|([^\[\]|]+))?\]\]|\{\{[wW]\|([^{}|]+)(?:\|([^{}|]+))?\}\}")
PUBLISHED = re.compile(r"\{\{\s*(?:publish|published|archived)\s*[|}]", re.I)


def paragraphs(content):
    if not PUBLISHED.search(content):
        return
    for index, line in enumerate(content.splitlines()):
        if line.startswith("=="):
            break
        if not line or not line.strip() or QUOTED.search(line):
            continue
        text = LINK.sub(lambda m: m[2] or m[1] or m[4] or m[3], line).replace("''", "")
        if not re.search(r"[<>{}\[\]]", text):
            yield index, text.strip()


def archive_articles():
    urls = parquet.read_table(SOURCES / "wikinews", columns=["url"])["url"].to_pylist()
    seen = {unquote(url.split("/wiki/")[-1]).replace("_", " ") for url in urls}
    with bz2.open(SOURCES / "wikinews-archive") as source:
        for _, page in iterparse(source):
            if not page.tag.endswith("}page"):
                continue
            if (page.findtext("{*}ns") == "0" and page.find("{*}redirect") is None
                    and page.findtext("{*}title") not in seen):
                revision = page.findtext("{*}revision/{*}id")
                for index, text in paragraphs(page.findtext("{*}revision/{*}text") or ""):
                    yield "wikinews-archive", f"{revision}#{index}", text
            page.clear()
