#!/usr/bin/env python3
"""Reads practice messages aloud, with thinking pauses between words.

Several copies can share the work: each one takes its own shard of the messages.
"""
import argparse
import json
import os
import random
import re
import sys
import types
import wave

import numpy as np


def block_espeak():
    """Leaves out the voice's optional pronunciation helper, which is GPL.

    Words the voice does not know are skipped, and hear.py later rejects those recordings.
    """

    def unavailable(*args, **kwargs):
        raise RuntimeError("not used")

    stub = types.ModuleType("misaki.espeak")
    stub.EspeakFallback = unavailable
    sys.modules["misaki.espeak"] = stub


block_espeak()
import mlx.core as mx  # noqa: E402
from mlx_audio.tts.utils import load_model  # noqa: E402

VOICE_MODEL = "mlx-community/Kokoro-82M-bf16"
VOICE_RATE = 24000
RECORDING_RATE = 16000
VOICES = (
    "af_heart af_bella af_nicole af_sarah af_kore af_aoede af_nova af_sky am_michael am_fenrir "
    "am_puck am_echo am_eric am_liam am_onyx am_adam bf_emma bf_isabella bf_alice bf_lily "
    "bm_george bm_fable bm_lewis bm_daniel"
).split()
# People pause longer around these words.
JOINING_WORDS = set(
    "and but so because that which if when or to the a of for with like um uh er i we".split()
)


class Voice:
    def __init__(self, name):
        self.model = load_model(name)
        self.pipelines = {}

    def speak(self, text, voice, speed):
        """Yields the audio of each part of the text, and its words with their times."""
        language = voice[0]
        if language not in self.pipelines:
            self.pipelines[language] = self.model._get_pipeline(language)
        parts = self.pipelines[language](text, voice=voice, speed=speed, split_pattern=r"\n+")
        for part in parts:
            audio = part.audio if part.audio is not None else part.output.audio
            yield np.array(audio).reshape(-1), (part.tokens or [])


def silence(seconds):
    return np.zeros(int(VOICE_RATE * seconds), np.float32)


def with_pauses(audio, tokens, pause_rate, rng):
    """The audio cut up, with silence after some of the words."""
    parts, position = [], 0
    for token, following in zip(tokens, tokens[1:]):
        if (
            not token.end_ts
            or not re.search(r"\w", token.text)
            or not re.search(r"\w", following.text)
        ):
            continue
        word = token.text.lower()
        if word in ("um", "uh", "er"):
            weight = 4
        elif word in JOINING_WORDS or following.text.lower() in JOINING_WORDS:
            weight = 2
        else:
            weight = 0.6
        if rng.random() < pause_rate * weight:
            cut = min(len(audio), int(token.end_ts * VOICE_RATE))
            if cut > position:
                parts += [audio[position:cut], silence(min(2.2, rng.lognormvariate(-0.35, 0.45)))]
                position = cut
    return parts + [audio[position:], silence(rng.uniform(0.15, 0.5))]


def record(voice, text, rng):
    """A recording at a random speed and volume, with a little background noise."""
    pause_rate = rng.choices([0, 0.035, 0.08], [0.35, 0.45, 0.2])[0]
    parts = []
    for audio, tokens in voice.speak(text, rng.choice(VOICES), rng.uniform(0.9, 1.25)):
        parts += with_pauses(audio, tokens, pause_rate, rng)
    audio = np.concatenate(parts).astype(np.float32)
    step = VOICE_RATE / RECORDING_RATE
    audio = np.interp(np.arange(0, len(audio), step), np.arange(len(audio)), audio)
    volume = rng.uniform(0.4, 1.0)
    noise = np.random.default_rng(rng.randrange(1 << 30))
    return audio * volume + noise.normal(0, rng.choice([0.0003, 0.001, 0.004]), len(audio))


def write_wav(path, audio):
    # Written under another name first, so a stopped run never leaves half a recording behind.
    with wave.open(path + ".tmp", "wb") as output:
        output.setnchannels(1)
        output.setsampwidth(2)
        output.setframerate(RECORDING_RATE)
        output.writeframes((np.clip(audio, -1, 1) * 32767).astype("<i2").tobytes())
    os.rename(path + ".tmp", path)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", help="rows written by sayrows.py")
    parser.add_argument("output", help="folder for the recordings")
    parser.add_argument("shard", type=int)
    parser.add_argument("shards", type=int)
    args = parser.parse_args()

    os.makedirs(args.output, exist_ok=True)
    with open(args.source, encoding="utf-8") as source:
        rows = [json.loads(line) for line in source][args.shard :: args.shards]
    mx.set_cache_limit(1 << 30)
    voice = Voice(VOICE_MODEL)
    for row in rows:
        path = f"{args.output}/{row['id']}.wav"
        if os.path.exists(path):
            continue
        try:
            audio = record(voice, row["say"], random.Random(row["id"]))
        except Exception as error:
            print("skip", row["id"], repr(error)[:80], flush=True)
            continue
        write_wav(path, audio)


if __name__ == "__main__":
    main()
