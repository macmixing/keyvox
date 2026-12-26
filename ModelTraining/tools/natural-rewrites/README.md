# Natural Rewrites Tools

The tools that made the data for `casual-alpha-10` and `polished-alpha-029` and trained both. The two runs share them:

- `ModelTraining/runs/casual/casual-alpha-10`
- `ModelTraining/runs/polished/alpha-029`

The tracked datasets are the record of what was trained on. The teacher's answers are random, so making the data again gives similar messages, not the same ones.

## Unpack a dataset

The rows are stored as `.jsonl.xz`. To unpack one file, or to unpack a whole dataset and check it against its manifest:

```bash
xz -dk ModelTraining/datasets/casual/casual-alpha-10-base/round-c/train.jsonl.xz

python3 ModelTraining/tools/natural-rewrites/unpack_dataset.py \
  ModelTraining/datasets/casual/casual-alpha-10-base \
  ModelTraining/runs/casual/casual-alpha-10/reports/dataset_manifest.json \
  <output-folder>
```

Do not commit the unpacked files.

## How the data was made

Every tool lists its arguments with `--help`.

1. **Messages.** A teacher model, [Qwen3.6-35B-A3B](https://huggingface.co/Qwen/Qwen3.6-35B-A3B) in 8-bit MLX form, writes finished messages (`gen_clean.py`), proofreads them (`gen_proof.py`), and writes a spoken and a Polished version of them (`gen_pair.py`). `teacher_prompts.py` holds what it is asked.
2. **Spoken versions.** `build.py` checks the teacher's answers (`message_rules.py`) and turns each message into what a dictation gives back: fillers, repeats, corrections, wrong periods and capitals, and missing punctuation (`corrupt.py`, `repairs.py`).
3. **Recordings, for round d.** `sayrows.py` writes what a person would say, and `say.py` reads it aloud with the [Kokoro-82M](https://huggingface.co/hexgrad/Kokoro-82M) voice through [mlx-audio](https://github.com/Blaizzy/mlx-audio), without its GPL eSpeak fallback. KeyVox's Parakeet and Whisper Base models transcribe the recordings. `hear.py` keeps the recordings whose words match the message, and `hold.py` sets some aside as a test.
4. **Misheard words, for round d.** `garble.py` adds misheard, missing and half-said words to both kinds of rows.
5. **The app's cleanup.** Every spoken version goes through the app's own dictation cleanup, so the adapter is trained on the text it gets in the app.
6. **Training sets.** `mix.py` joins the new rows with long dictations and rows of the existing datasets. `topup.py` and `nudge.py` make the two short sets that follow the rounds.
7. **Addresses.** `drop_addresses.py` drops every row with a written email address outside `example.com` and `example.org`. It runs on the sets of `mix.py` before `topup.py` reads them, and on the set of `topup.py` before `nudge.py` reads it, because the existing datasets hold such addresses too.

Two steps run KeyVox itself and have no script here:

- Transcribing: one file per dictation model, with a row `{"id", "text"}` for each recording.
- The cleanup: `TranscriptionPostProcessor` in `KeyVoxCore`, in English, with paragraphs and lists on and an empty dictionary. Its result is added to each row as `base`.

### Settings

| Messages | `gen_clean.py` seed and focus | Rows for round c: seed, copies, unchanged share | Rows for round d |
|---|---|---|---|
| General | 11 | 11, 2, 0.22 | 51, 1, 0.3 |
| Numbers | 77, `numbers` | 12, 3, 0.22 | 52, 2, 0.3 |
| Kept details | 202, `keep` | 13, 3, 0.40 | 53, 1, 0.3 |
| Mixed | 101, `mix` | not used | 54, 1, 0.3 |

- The general and number messages were written before the teacher was asked for different sentence rhythms.
- The mixed messages have no spoken or Polished version, so round d is smaller for Polished.
- Recordings: `sayrows.py` seed 1 at 1 per message and seed 2 at 1.3 for the first three groups, and seed 3 at 1 for the mixed messages.
- `hold.py` set aside 150 messages for each dictation model.
- `garble.py`: seed 55 and share 0.3 for the rows of `build.py`, and seed 77 and share 0.15 for the recordings.
- `mix.py`: seed 2 with `--messages-per-long 14` for round c, and seed 9 for round d. `topup.py`: seed 21.

### Validation messages

`mix.py` holds out one message in fifty. The message itself decides, so every round holds out the same ones. A recording of several messages is left out when only some of them are held out. A validation answer that is also part of a training answer is removed. `topup.py` and `nudge.py` read the validation rows of round d with `--valid` and leave out every row that holds one of their answers.

### Blocked words

`build.py` and `sayrows.py` leave out every finished, spoken or Polished text with a word from the file given with `--blocked-words`. The file holds plain words or regular expressions, one per line. An expression has to match all the letters of a word, with case and accents folded. The file that `Tools/KeyVoxTypingModels/offensive_words.py` writes works as it is.

The option does not cover words that come in later, from the transcriptions, `garble.py` or the existing datasets.

### Test messages

`mix.py` and `topup.py` leave out new rows that share a run of five words with a message in `--test-files`. The test files are not in the repository.

Round c was made before two of the three test files existed, and it holds many of the messages that `hold.py` later set aside. The top-up set draws on round c. Results on the recorded test are therefore not results on unseen messages.

## Training

The run scripts do every step from the tracked data to the app's file:

1. `unpack_dataset.py` unpacks and checks the data.
2. `dequant.py` writes the weights of the app's Q4_K_M file as a model folder, and `to_bfloat16.py` converts it to the precision training runs in. The adapter then learns against the model it runs with.
3. MLX LoRA trains each round with the configs of the run. `blend.py` averages the effect of two adapters and fits the result back into rank 16.
4. `export_adapter.sh` writes the f32 GGUF file with `runs/polished/alpha-028/scripts/export_runtime_adapter.py`. Its strength is set to 384, three quarters of the trained 512.

Install `requirements.txt` first. `say.py` also needs `mlx-audio`, `misaki`, `num2words`, `spacy` and its `en_core_web_sm` model.
