# KeyVox Voice Creation

Makes a KeyVox Speak voice from a source recording of a person speaking. The result is the same
kind of voice prompt file the app downloads for its voices, made with the encoder that belongs to
the Speak engine the app runs.

## How a Speak voice works

A Speak voice is not trained. The engine copies how one short source recording sounds: the
speaker's voice, their pace and pauses, their loudness and tone, and the sound of the room and
microphone. The voice encoder turns the source, as 24 kHz mono speech, into a voice prompt of one
frame for every 80 ms, each frame 1,024 values (4,096 bytes). A source can be at most 20 seconds
long (250 frames); the engine refuses a longer voice prompt.

`KeyVoxTTS`'s `PocketTTSModelSource` names the model repository, its revision, the engine files,
and the voice encoder files. The app downloads its engine from the same list, so a voice made
here always matches the engine that speaks it.

## Recording

- Format: WAV, mono, 24-bit, any sample rate (48 kHz works well).
- Effects: none while recording. Turn off noise reduction, compression, reverb, and automatic
  gain. The voice reproduces whatever the recording sounds like.
- Level: never clipping. The tool refuses a source that clips.
- Microphone: about a hand's width away, the same distance for every passage.
- Room: quiet, with fans and air conditioning off.
- Speaking: natural speech in passages of about 10 seconds, with about three seconds of quiet
  between passages. One long file is fine.

Recordings, sources, and voice files of a real person are personal data. Keep them outside the
repository.

## Preparing the source

The source is the exact audio the voice is made from, and the tool encodes it as it is. Prepare
it in any audio editor:

- One passage of natural speech, up to 20 seconds.
- Start on the first word, with little silence before it; long silences in the source become
  long pauses in the voice.
- End on a pause: fade out the last 20 ms and add about 80 ms of silence.
- Set its loudness. The voice speaks at about the loudness of its source, and a preview speaks at
  that loudness. In the app, each voice plays through its playback gain
  (`KeyVoxTTSVoice.playbackGainDecibels`), which brings every voice to -23 LUFS; a new voice gets
  its gain from its preview's loudness. Keep the source's peaks well below full scale so the gain
  has room.
- Shape its tone if needed. Compare a preview with the app's other voices; the voice may sound
  darker or brighter than its source, and EQ on the source carries into the voice.

## Making the voice

Run every command from this folder. The first command that needs the models downloads the
engine and the encoder (about 700 MB) into `~/Library/Caches/KeyVoxVoiceCreation/<revision>`
and checks each file's SHA-256 value; `--models <folder>` puts them elsewhere.

1. Find the passages in a long recording:

   ```sh
   swift run KeyVoxVoiceCreation takes ~/KeyVoxVoices/<speaker>/session.wav
   ```

   Each line gives a passage's start, end, length, and peak level. Cut the source from one of
   them.

2. Make the voice from the source:

   ```sh
   swift run KeyVoxVoiceCreation make ~/KeyVoxVoices/<speaker>/source.wav --out ~/KeyVoxVoices/<speaker>/voice
   ```

   The folder gets `audio_prompt.bin` (the voice) and `voice.json` (the source file and its
   SHA-256 value, the source length, the prompt size and SHA-256 value, and the model revision).

3. Listen to the voice through the app's own Speak runtime:

   ```sh
   swift run KeyVoxVoiceCreation speak ~/KeyVoxVoices/<speaker>/voice/audio_prompt.bin --out ~/KeyVoxVoices/<speaker>/voice/preview.wav
   ```

   `--text "..."` speaks other text. `--seed <number>` picks the take: the same voice, text, and
   seed always give the same preview, and previews with one seed differ only by the voice.

4. Adjust the source and repeat steps 2 and 3 until the voice sounds right.

## Reproducing a published voice

The same source always gives the same voice prompt. Running `make` on a voice's published source
recording gives back its published voice prompt file byte for byte.
