"""Replay the random draws from pinned source data, independent of ASR and panel votes."""
import argparse
from collections import defaultdict
import hashlib
import io
import json
from pathlib import Path
import tarfile

import numpy as np
import soundfile as sf
import pyarrow.parquet as parquet

from panel import manifest
from prepare import SOURCES, fetch


def passages(stream):
    samples, rate = sf.read(stream)
    if rate != 24000 or samples.ndim != 1:
        raise ValueError("Expected mono YODAS2 audio at 24 kHz")
    # Cut at the quietest adjacent pair of 100 ms frames in the search window.
    frames = samples[:len(samples) // 2400 * 2400].reshape(-1, 2400)
    power = np.mean(frames ** 2, axis=1)
    cost = power[1:] + power[:-1]
    start = 0
    while len(frames) - start >= 202:
        end = len(frames)
        if end - start > 300:
            end = start + 202 + int(np.argmin(cost[start + 201:start + 300]))
        yield str(start / 10), str(end / 10)
        start = end


def population(root, name, source, clips):
    if name == "fleurs":
        for file in source["files"]:
            if file.endswith(".tsv"):
                for line in fetch(root, source, file).read_text().splitlines():
                    _, origin, _, _, _, frames, _ = line.split("\t")
                    if 4 <= int(frames) / 16000 <= 26:
                        yield origin, "", ""
    elif name == "voxpopuli":
        reserved = {c["speaker"] for c in clips if c["split"] == "test"}
        for file in source["files"]:
            if not Path(file).name.startswith("train-"):
                continue
            for batch in parquet.ParquetFile(fetch(root, source, file)).iter_batches(batch_size=32):
                for row in batch.to_pylist():
                    speaker = str(row["speaker_id"])
                    if not speaker.isdigit() or int(speaker) < 1 or "ep:" + speaker in reserved:
                        continue
                    if not row["is_gold_transcript"] or not row["raw_text"]:
                        continue
                    if 5 <= sf.info(io.BytesIO(row["audio"]["bytes"])).duration <= 24:
                        yield row["audio_id"], "", ""
    elif name == "yodas2":
        # Speaker eligibility comes from spoken introductions, before interval sampling.
        by_file = defaultdict(set)
        for clip in clips:
            if clip["selection"] == "random":
                by_file[source["paths"]["audio"].format(shard=clip["shard"])].add(clip["origin"])
        for file, origins in by_file.items():
            with tarfile.open(fetch(root, source, file), "r|gz") as archive:
                for member in archive:
                    origin = Path(member.name).name
                    if origin in origins:
                        for start, end in passages(io.BytesIO(archive.extractfile(member).read())):
                            yield origin, start, end


def verify_draw(name, frame, clips, design):
    def key(entry):
        origin, start, _ = entry
        return hashlib.sha256(f"{design['seed']}/{name}/{origin}/{start}".encode()).digest()

    ordered = sorted(frame, key=key)
    if len(ordered) != design["eligible"] or len(set(ordered)) != len(ordered):
        raise ValueError(f"Unexpected sampling frame for {name}")
    expected = [(str(i), *entry) for i, entry in enumerate(ordered[:design["draw"]], 1)]
    drawn = [(c["rank"], c["origin"], c["start"], c["end"])
             for c in clips if c["selection"] == "random"]
    if sorted(drawn) != sorted(expected):
        raise ValueError(f"Random draw mismatch for {name}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("root", type=Path)
    root = parser.parse_args().root
    candidates = manifest(root / "candidate.jsonl")
    for name, source in json.loads((SOURCES / "sources.json").read_text()).items():
        rows = [c for c in candidates.values() if c["source"] == name]
        verify_draw(name, population(root, name, source, rows), rows, source["sampling"])
        print(name, source["sampling"]["draw"], "draws verified")
