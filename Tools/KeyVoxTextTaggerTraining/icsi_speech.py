"""Cut the headset recordings of ICSI meetings into passages, with the human transcript's punctuation."""
import argparse
from collections import defaultdict
from pathlib import Path
import re
import subprocess
import xml.etree.ElementTree as ElementTree

import numpy as np

from meeting_passages import Token, passage_cuts, written
from speech_clips import RATE, SpeechClips

NOTES = {"Comment", "VocalSound", "NonVocalSound", "Pause"}
# Speech the transcriber could not write down for certain.
UNCLEAR = {"Uncertain", "Foreign"}
# A word the speaker broke off, and a dash where the speaker started the phrase over.
BROKEN_OFF = re.compile(r"(?<=\w)-(?=\s|$)")
RESTART = re.compile(r"\s-(?=\s+[a-z])")


def said(segment):
    """The words of a segment, or None when part of it is unclear."""
    parts = [segment.text or ""]
    for element in segment:
        if element.tag in UNCLEAR:
            return None
        if element.tag not in NOTES:
            inner = said(element)
            if inner is None:
                return None
            parts.append(inner)
        parts.append(element.tail or "")
    # An underscore parts spelled letters.
    text = " ".join("".join(parts).replace("_", "").split())
    return None if "@@" in text else RESTART.sub("", BROKEN_OFF.sub("", text))


def streams(transcript):
    """Each person's speech in order. Lists of digits read aloud count as speech without a transcript."""
    found = defaultdict(list)
    for segment in transcript.iter("Segment"):
        text = None if segment.get("DigitTask") else said(segment)
        if text == "":
            continue
        # Only whole segments are timed, so a passage starts and ends with one.
        start, end = float(segment.get("StartTime")), float(segment.get("EndTime"))
        body = text and text.rstrip(".?!")
        stream = found[segment.get("Participant")]
        stream.append(Token(start, end, body, False))
        if body != text:
            stream.append(Token(end, end, text[-1], True))
    return found


def headsets(transcript):
    """The recording of each person's own headset."""
    return {person.get("Name"): person.get("Channel") for person in transcript.iter("Participant")}


def samples(recording):
    """The release compresses its recordings, which only ffmpeg reads."""
    command = ["ffmpeg", "-v", "error", "-i", recording, "-f", "s16le", "-ac", "1", "-ar", str(RATE), "-"]
    return np.frombuffer(subprocess.run(command, check=True, capture_output=True).stdout, np.int16)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("transcripts", type=Path, help="Folder with the original .mrt transcripts")
    parser.add_argument("recordings", type=Path, help="Folder with the recordings, <meeting>/<channel>.sph")
    args = parser.parse_args()
    clips = SpeechClips(args.output)
    for path in sorted(args.transcripts.glob("*.mrt")):
        transcript = ElementTree.parse(path)
        channels = headsets(transcript)
        for person, stream in streams(transcript).items():
            recording = args.recordings / path.stem / f"{channels.get(person)}.sph"
            # Nobody else is close to this microphone, so only this person's own speech parts the passages.
            found = list(passage_cuts(stream)) if recording.exists() else []
            audio = samples(recording) if found else None
            for passage, (start, end) in found:
                clips.add(f"ic_{path.stem}{person}_{round(passage[0].start * 100)}",
                          audio[round(start * RATE):round(end * RATE)], text=written(passage),
                          speaker=f"icsi:{person}", origin=path.stem)
        print(path.stem, flush=True)
    clips.save()


if __name__ == "__main__":
    main()
