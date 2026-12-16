"""Extract LibriSpeech readings with their LibriSpeech-PC transcripts for the dictation heads."""
import argparse
from collections import Counter
import io
import json
from pathlib import Path
import random

import pyarrow.parquet as parquet
import soundfile

from speech_clips import PINS, RATE, SpeechClips

# Readings shorter than this rarely hold a pause inside a sentence.
MINIMUM_SECONDS = 9
# No more of one reader than this from a shard.
READER_LIMIT = 28
READERS = frozenset(PINS["sources"]["librispeech"]["speakers"])
# The held-out readers recorded far more than the other sources' proof speakers, so only this many of their
# readings are captured and scored.
PROOF_READINGS = 3_000


def transcripts(folder):
    """The punctuated and cased text of each utterance."""
    found = {}
    for manifest in sorted(folder.rglob("*.json")):
        for line in manifest.read_text().splitlines():
            row = json.loads(line)
            found[Path(row["audio_filepath"]).stem] = row["text"]
    return found


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("transcripts", type=Path, help="Unpacked LibriSpeech-PC manifests")
    parser.add_argument("shards", nargs="+", type=Path)
    args = parser.parse_args()
    texts, clips = transcripts(args.transcripts), SpeechClips(args.output)
    for shard in args.shards:
        table, readings = parquet.read_table(shard, columns=["id", "speaker_id", "audio"]), Counter()
        order = list(range(table.num_rows))
        random.Random(f"ls-{shard.parent.name.replace('.', '-')}-{shard.stem}").shuffle(order)
        for index in order:
            name, speaker = table["id"][index].as_py(), str(table["speaker_id"][index].as_py())
            if speaker not in READERS or readings[speaker] >= READER_LIMIT or name not in texts:
                continue
            samples, rate = soundfile.read(io.BytesIO(table["audio"][index].as_py()["bytes"]), dtype="int16")
            if rate != RATE or len(samples) / RATE < MINIMUM_SECONDS:
                continue
            readings[speaker] += 1
            clips.add(f"ls_{name}", samples, text=texts[name], speaker=f"lt:{speaker}", origin=name)
        print(shard.name, readings.total(), flush=True)
    clips.save(proof_clips=PROOF_READINGS)


if __name__ == "__main__":
    main()
