"""Extract speaker-disjoint VoxPopuli training speech for real engine transcripts."""
import argparse
import csv
import hashlib
import io
import json
from pathlib import Path

import pyarrow.parquet as parquet
import soundfile

from dataset import DATA

PREFIX = "t"


def excluded_speakers():
    with (DATA / "clips.csv").open() as rows:
        return {row["speaker"] for row in csv.DictReader(rows) if row["speaker"].startswith("ep:")}


def extract(shards, output, limit, seconds, gold_only=True):
    reserved = excluded_speakers()
    (output / "wav").mkdir(parents=True, exist_ok=True)
    manifest, references = [], []
    for number, shard in enumerate(shards):
        candidates = []
        file = parquet.ParquetFile(shard)
        for batch in file.iter_batches(batch_size=64, columns=["audio_id", "speaker_id", "is_gold_transcript",
                                                               "raw_text", "audio"]):
            for record in batch.to_pylist():
                speaker = "ep:" + str(record["speaker_id"])
                if ((gold_only and not record["is_gold_transcript"]) or record["speaker_id"] in (None, "None")
                        or speaker in reserved or not record["raw_text"].strip()):
                    continue
                data = record["audio"]["bytes"]
                with soundfile.SoundFile(io.BytesIO(data)) as sound:
                    if sound.samplerate != 16000 or sound.channels != 1:
                        continue
                    duration = sound.frames / sound.samplerate
                if not seconds[0] <= duration <= seconds[1]:
                    continue
                rank = hashlib.sha256(f"v2/{record['audio_id']}".encode()).hexdigest()
                candidates.append((not record["is_gold_transcript"], rank, record["audio_id"], speaker,
                                   record["raw_text"], data, duration))
        candidates.sort()
        for _, rank, origin, speaker, text, data, duration in candidates[:limit]:
            uid = f"{PREFIX}{number}_{rank[:12]}"
            path = output / "wav" / (uid + ".wav")
            path.write_bytes(data)
            digest = hashlib.sha256(data).hexdigest()
            manifest.append(dict(id=uid, split="train", audio=f"wav/{uid}.wav", sha256=digest))
            references.append(dict(id=uid, speaker=speaker, origin=origin, text=text, seconds=duration,
                                   shard=Path(shard).name))
        print(shard, len(candidates), flush=True)
    with (output / "train.jsonl").open("w") as out:
        out.writelines(json.dumps(row) + "\n" for row in manifest)
    with (output / "references.jsonl").open("w") as out:
        out.writelines(json.dumps(row) + "\n" for row in references)
    hours = sum(r["seconds"] for r in references) / 3600
    print(len(manifest), "clips", round(hours, 2), "hours", len({r["speaker"] for r in references}), "speakers")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("shards", nargs="+")
    parser.add_argument("--limit", type=int, default=4000)
    parser.add_argument("--all", action="store_true", help="also take segments without a gold flag")
    args = parser.parse_args()
    extract(args.shards, args.output, args.limit, (4.0, 30.0), not args.all)
