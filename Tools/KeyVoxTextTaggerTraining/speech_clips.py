"""Write recordings, capture manifests and references for the dictation heads, with the proof speakers apart
and without the speakers of the audio-checked panel."""
import csv
import hashlib
import json

import soundfile

from dataset import DATA

PINS = json.loads((DATA / "dictation-speech.json").read_text())
HELD_OUT = frozenset(PINS["held_out_speakers"])
RATE = 16_000
with (DATA / "clips.csv").open() as panel:
    # The panel's dev recordings set the cut-offs, so its speakers never teach the heads.
    PANEL = frozenset(row["speaker"] for row in csv.DictReader(panel) if row["speaker"])


def speech_set(speaker):
    """`train` teaches the heads and `proof` is scored once at the end. A panel speaker is in neither."""
    if speaker in HELD_OUT:
        return "proof"
    return None if speaker in PANEL else "train"


class SpeechClips:
    def __init__(self, folder):
        self.folder = folder
        self.sets = {"train": {}, "proof": {}}
        self.digests = {}
        (folder / "wav").mkdir(parents=True, exist_ok=True)

    def add(self, name, samples, *, text, speaker, origin):
        chosen = speech_set(speaker)
        if chosen is None:
            return
        path = self.folder / "wav" / f"{name}.wav"
        soundfile.write(path, samples, RATE, subtype="PCM_16")
        self.digests[name] = hashlib.sha256(path.read_bytes()).hexdigest()
        self.sets[chosen][name] = dict(
            text=text, speaker=speaker, origin=origin, seconds=len(samples) / RATE)

    def save(self, proof_clips=None):
        """A KeyVoxEvalRunner manifest and a references file for each set. With `proof_clips` the proof set keeps
        that many clips, the ones whose names have the lowest SHA-1."""
        if proof_clips is not None:
            kept = set(sorted(self.sets["proof"], key=lambda clip: hashlib.sha1(clip.encode()).hexdigest())[:proof_clips])
            self.sets["proof"] = {clip: row for clip, row in self.sets["proof"].items() if clip in kept}
        for name, references in self.sets.items():
            clips = [dict(id=clip, split="train", audio=f"wav/{clip}.wav", sha256=self.digests[clip])
                     for clip in references]
            (self.folder / f"{name}.jsonl").write_text("".join(json.dumps(clip) + "\n" for clip in clips))
            (self.folder / f"{name}-references.json").write_text(json.dumps(references))
            hours = sum(row["seconds"] for row in references.values()) / 3600
            print(name, len(references), "clips", round(hours, 1), "hours",
                  len({row["speaker"] for row in references.values()}), "speakers")
