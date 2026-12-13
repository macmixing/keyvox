"""Write independently shuffled gzip JSONL shards addressed by SHA-256."""
import gzip
import json
from pathlib import Path
import tempfile

from dataset import LOCAL, digest
from calibration import CONFIG

DIRECTORY = LOCAL / "shards"


def encode(row):
    return (json.dumps(row, ensure_ascii=False, separators=(",", ":")) + "\n").encode()


def write(rows, rng):
    DIRECTORY.mkdir(exist_ok=True)
    rng.shuffle(rows)
    shards = []
    size = CONFIG["shard_rows"]
    for start in range(0, len(rows), size):
        chunk = rows[start:start + size]
        with tempfile.NamedTemporaryFile(dir=DIRECTORY, delete=False) as raw:
            with gzip.GzipFile(filename="", fileobj=raw, mode="wb", compresslevel=1, mtime=0) as out:
                out.writelines(chunk)
        pending = Path(raw.name)
        sha = digest(pending)
        path = DIRECTORY / f"{sha}.jsonl.gz"
        pending.replace(path)
        shards.append(dict(sha256=sha, bytes=path.stat().st_size, rows=len(chunk)))
    return shards


def read(shard):
    path = DIRECTORY / (shard["sha256"] + ".jsonl.gz")
    if path.stat().st_size != shard["bytes"] or digest(path) != shard["sha256"]:
        raise ValueError(f"Damaged training shard {path}")
    count = 0
    with gzip.open(path) as rows:
        for line in rows:
            count += 1
            yield json.loads(line)
    if count != shard["rows"]:
        raise ValueError("Shard length mismatch")
