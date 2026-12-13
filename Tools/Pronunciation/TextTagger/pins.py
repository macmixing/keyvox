"""Fetch only build-time sources pinned by the English tagger."""
import bz2
import hashlib
import json
from pathlib import Path
import urllib.request

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
WORK = ROOT / "ModelTraining/artifacts/text-tagger/english"
SOURCES = WORK / "sources"
OUTPUT = ROOT / "Tools/Models/text-tagger"
PINS = json.loads((HERE / "sources.lock.json").read_text())["sources"]


def digest(path):
    with path.open("rb") as stream:
        return hashlib.sha256(stream.read()).hexdigest()


def fetch():
    SOURCES.mkdir(parents=True, exist_ok=True)
    for source in PINS:
        path = SOURCES / source["id"]
        if "shards" in source:
            path.mkdir(exist_ok=True)
            for name, expected in source["shards"].items():
                shard = path / name
                if not shard.exists():
                    urllib.request.urlretrieve(source["url"] + name, shard)
                if digest(shard) != expected:
                    raise ValueError(f"Source hash mismatch: {shard}")
            continue
        if path.name == "tatoeba":
            if not path.exists():
                raise FileNotFoundError(f"Stage the rewound English snapshot at {path}")
            with bz2.open(path) as stream:
                actual = hashlib.file_digest(stream, "sha256").hexdigest()
        else:
            if not path.exists():
                urllib.request.urlretrieve(source["url"], path)
            actual = digest(path)
        if actual != source["sha256"]:
            raise ValueError(f"Source hash mismatch: {path}")


if __name__ == "__main__":
    fetch()
