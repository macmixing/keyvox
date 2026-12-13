"""Recreate pinned English passages without reading YODAS2 captions."""
import argparse
import csv
import hashlib
import io
import json
from pathlib import Path
import tarfile
import urllib.request

import pyarrow.parquet as parquet
import soundfile as sf

from panel import manifest

REPO = Path(__file__).resolve().parents[3]
SOURCES = REPO / "ModelTraining/datasets/text-tagger"


def fetch(root, source, file):
    path = root / file
    if not path.exists():
        url = f"https://huggingface.co/datasets/{source['dataset']}/resolve/{source['revision']}/{file}"
        path.parent.mkdir(exist_ok=True, parents=True)
        partial = path.with_suffix(".partial")
        with urllib.request.urlopen(url, timeout=120) as response, partial.open("wb") as output:
            while chunk := response.read(1024 * 1024):
                output.write(chunk)
        partial.rename(path)
    with path.open("rb") as data:
        if hashlib.file_digest(data, "sha256").hexdigest() != source["files"][file]:
            raise ValueError(f"Source mismatch: {path}")
    return path


def extract(source, files, selected):
    if source == "voxpopuli":
        for batch in parquet.ParquetFile(files["audio"]).iter_batches(batch_size=32):
            for record in batch.to_pylist():
                if row := selected.get(record["audio_id"]):
                    if row["speaker"] != "ep:" + record["speaker_id"] or not record["is_gold_transcript"]:
                        raise ValueError(row["id"])
                    yield row, io.BytesIO(record["audio"]["bytes"]), record["raw_text"]
        return
    prompts = {}
    if source == "fleurs":
        for line in files["metadata"].read_text().splitlines():
            _, name, text, *_ = line.split("\t")
            prompts[name] = text
    with tarfile.open(files["audio"], "r|gz") as archive:
        for member in archive:
            name = Path(member.name).name
            if member.isfile() and name in selected:
                # Read only the required prefix of long, uncompressed PCM members.
                needed = max(float(r["end"] or 0) for r in selected[name])
                size = int(needed * 24000 * 2) + 65536 if needed else member.size
                raw = archive.extractfile(member).read(size)
                for row in selected[name]:
                    yield row, io.BytesIO(raw), prompts.get(name)


def materialize(root):
    sources = json.loads((SOURCES / "sources.json").read_text())
    with (SOURCES / "clips.csv").open() as file:
        rows = list(csv.DictReader(file))
    wav = root / "wav"
    wav.mkdir(parents=True, exist_ok=True)
    prompts, clips = {}, {}
    for name, source in sources.items():
        subset = [r for r in rows if r["source"] == name]
        for shard in sorted({r["shard"] for r in subset}):
            selected = {}
            for row in subset:
                if row["shard"] != shard:
                    continue
                if name == "voxpopuli":
                    selected[row["origin"]] = row
                else:
                    selected.setdefault(row["origin"], []).append(row)
            files = {k: fetch(root, source, path.format(shard=shard))
                     for k, path in source["paths"].items()}
            for row, stream, prompt in extract(name, files, selected):
                uid = row["id"]
                if uid in clips:
                    raise ValueError(uid)
                with sf.SoundFile(stream) as data:
                    frames = data.frames
                    if name == "yodas2":
                        start, end = (float(row[k]) for k in ("start", "end"))
                        if not 20 <= end - start <= 60:
                            raise ValueError(uid)
                        data.seek(round(start * data.samplerate))
                        frames = round((end - start) * data.samplerate)
                    audio = data.read(frames)
                    if len(audio) != frames:
                        raise ValueError(uid)
                    path = wav / f"{uid}.wav"
                    sf.write(path, audio, data.samplerate, subtype="PCM_16")
                if hashlib.sha256(path.read_bytes()).hexdigest() != row["sha256"]:
                    raise ValueError(f"Clip mismatch: {uid}")
                clips[uid] = {**row, "speaker": row["speaker"] or None, "audio": f"wav/{path.name}"}
                if prompt:
                    prompts[uid] = prompt
    if len(clips) != len(rows):
        raise ValueError("Missing source clips")
    path = root / "candidate.jsonl"
    path.write_text("".join(json.dumps(clips[r["id"]]) + "\n" for r in rows))
    manifest(path)
    (root / "prompts.json").write_text(json.dumps(prompts, ensure_ascii=False))


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("directory", type=Path)
    materialize(parser.parse_args().directory)
