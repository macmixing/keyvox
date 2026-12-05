# KeyVox Voice Creation

Makes a KeyVox Speak voice from a recording of a person speaking. The result is the same kind
of voice prompt file the app downloads for its catalog voices, made with the encoder that
belongs to the Speak engine the app runs.

## How a Speak voice works

A Speak voice is not trained. The engine copies how one short clip of the speaker sounds: their
voice, their pace, and the sound of the room and microphone. The voice encoder turns exactly
10 seconds of 24 kHz mono speech into a voice prompt of 125 frames of 1,024 values, a
512,000-byte file. The words spoken do not matter; a recording with several passages of natural
speech lets the best 10 seconds be chosen.

`KeyVoxTTS`'s `PocketTTSModelSource` names the model repository, its revision, the engine files,
and the voice encoder files. The app downloads its engine from the same list, so a voice made
here always matches the engine that speaks it.

## Recording

- Format: WAV, mono, 24-bit, any sample rate (48 kHz works well).
- Effects: none. Turn off noise reduction, compression, EQ, reverb, and automatic gain. The
  voice reproduces whatever the recording sounds like.
- Level: the loudest words around −6 dBFS, never clipping. The tool refuses a clip that clips.
- Microphone: about a hand's width away, the same distance for every passage.
- Room: quiet, with fans and air conditioning off.
- Speaking: natural speech in passages of at least 10 seconds, with about three seconds of quiet
  between passages. One long file is fine.

Recordings, clips, and voice files of a real person are personal data. Keep them outside the
repository.

## Making the voice

Run every command from this folder. The first command that needs the models downloads the
engine and the encoder (about 700 MB) into `~/Library/Caches/KeyVoxVoiceCreation/<revision>`
and checks each file's SHA-256 value; `--models <folder>` puts them elsewhere.

1. Find the passages in the recording:

   ```sh
   swift run KeyVoxVoiceCreation takes ~/KeyVoxVoices/<speaker>/session.wav
   ```

   Each line gives a passage's start, end, length, and peak level.

2. Make a candidate voice from a passage's start time:

   ```sh
   swift run KeyVoxVoiceCreation make ~/KeyVoxVoices/<speaker>/session.wav --start 42.10 --out ~/KeyVoxVoices/<speaker>/take-03
   ```

   The folder gets `clip.wav` (the 10 seconds the voice is made from), `audio_prompt.bin`
   (the voice), and `voice.json` (the source recording, start time, prompt size, SHA-256 value,
   and model revision).

3. Listen to the candidate through the app's own Speak runtime:

   ```sh
   swift run KeyVoxVoiceCreation speak ~/KeyVoxVoices/<speaker>/take-03/audio_prompt.bin --out ~/KeyVoxVoices/<speaker>/take-03/preview.wav
   ```

   `--text "..."` speaks other text. Every preview uses the same random seed, so previews of
   different takes differ only by the voice.

4. Repeat steps 2 and 3 for the best-sounding passages and keep the one that sounds most like
   the speaker.
