"""Cut the headset recordings of AMI meetings into passages, with the human transcript's punctuation."""
import argparse
from pathlib import Path
import xml.etree.ElementTree as ElementTree

import soundfile

from meeting_passages import Token, passage_cuts, written
from speech_clips import RATE, SpeechClips

NITE = "{http://nite.sourceforge.net/}"


def participants(annotations):
    """The person and the headset behind each meeting's letters."""
    found = {}
    for meeting in ElementTree.parse(annotations / "corpusResources/meetings.xml").getroot().iter("meeting"):
        for speaker in meeting.iter("speaker"):
            letter = speaker.get(NITE + "agent") or speaker.get("nxt_agent")
            found[meeting.get("observation"), letter] = speaker.get("global_name"), speaker.get("channel")
    return found


def tokens(path):
    """Words and marks in order, with None where speech has no transcript."""
    found = []
    for element in ElementTree.parse(path).getroot():
        timed = element.get("starttime") is not None and element.get("endtime") is not None
        if element.tag == "w" and timed:
            # An underscore parts spelled letters.
            text = (element.text or "").strip().replace("_", "")
            found.append(Token(float(element.get("starttime")), float(element.get("endtime")), text,
                               element.get("punc") == "true"))
        elif element.tag == "gap" or element.tag == "w":
            found.append(None)
    return found


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("annotations", type=Path, help="Unpacked AMI manual annotations")
    parser.add_argument("recordings", type=Path, help="Folder with the recordings, <meeting>.Headset-<number>.wav")
    args = parser.parse_args()
    people, clips = participants(args.annotations), SpeechClips(args.output)
    for path in sorted((args.annotations / "words").glob("*.words.xml")):
        meeting, letter = path.name.split(".")[:2]
        person, headset = people.get((meeting, letter), (None, None))
        recording = args.recordings / f"{meeting}.Headset-{headset}.wav"
        if person is None or not recording.exists():
            continue
        samples, rate = soundfile.read(recording, dtype="int16")
        if rate != RATE or samples.ndim != 1:
            raise ValueError(f"Unexpected format in {recording.name}")
        # Nobody else is close to this microphone, so only this person's own speech parts the passages.
        for passage, (start, end) in passage_cuts(tokens(path)):
            clips.add(f"am_{meeting}{letter}_{round(passage[0].start * 100)}",
                      samples[round(start * rate):round(end * rate)], text=written(passage),
                      speaker=f"ami:{person}", origin=meeting)
        print(path.name, flush=True)
    clips.save()


if __name__ == "__main__":
    main()
