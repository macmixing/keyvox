"""Extract every usable VoxPopuli English segment for the dictation heads."""
import argparse
import io
from pathlib import Path

import pyarrow.parquet as parquet
import soundfile

from speech_clips import RATE, SpeechClips

SECONDS = 3, 30


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("shards", nargs="+", type=Path)
    args = parser.parse_args()
    clips = SpeechClips(args.output)
    for shard in args.shards:
        key, count = shard.name.split("-of")[0], 0
        for batch in parquet.ParquetFile(shard).iter_batches(64, columns=["audio_id", "speaker_id", "raw_text", "audio"]):
            for row in batch.to_pylist():
                text = (row["raw_text"] or "").strip()
                if row["speaker_id"] in (None, "None") or not text:
                    continue
                samples, rate = soundfile.read(io.BytesIO(row["audio"]["bytes"]), dtype="int16")
                if rate != RATE or samples.ndim != 1 or not SECONDS[0] <= len(samples) / RATE <= SECONDS[1]:
                    continue
                clips.add(f"vp_{key}_{count:05d}", samples, text=text, speaker=f"ep:{row['speaker_id']}",
                          origin=row["audio_id"])
                count += 1
        print(shard.name, count, flush=True)
    clips.save()


if __name__ == "__main__":
    main()
