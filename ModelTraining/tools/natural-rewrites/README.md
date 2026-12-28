# Natural Rewrites Tools

The tools that made the data for `casual-alpha-10` and `polished-alpha-029` and trained both. The two runs share them:

- `ModelTraining/runs/casual/casual-alpha-10`
- `ModelTraining/runs/polished/alpha-029`

The tracked datasets are the record of what was trained on. The teacher's answers are random, so making the data again gives similar messages, not the same ones.

## Unpack a dataset

The rounds of a style share most of their rows. `rows.jsonl.xz` holds every different row once, and each `.rows.xz` lists the rows of one training or validation file in order. To rebuild the files and check them against the manifest:

```bash
python3 ModelTraining/tools/natural-rewrites/unpack_dataset.py \
  ModelTraining/datasets/casual/casual-alpha-10-base \
  ModelTraining/runs/casual/casual-alpha-10/reports/dataset_manifest.json \
  <output-folder>
```

Add `--parts round-n` to unpack only some of the parts. Do not commit the unpacked files.

`pack_dataset.py` packs a folder of such files again and updates their row counts and SHA-256 in the manifest.

## How the data was made

Every tool lists its arguments with `--help`.

1. **Messages.** A teacher model, [Qwen3.6-35B-A3B](https://huggingface.co/Qwen/Qwen3.6-35B-A3B) in 8-bit MLX form, writes finished messages (`gen_clean.py`), proofreads them (`gen_proof.py`), and writes a spoken and a Polished version of them (`gen_pair.py`). `teacher_prompts.py` holds what it is asked.
2. **Spoken versions.** `build.py` checks the teacher's answers (`message_rules.py`) and turns each message into what a dictation gives back: fillers, repeats, corrections, wrong periods and capitals, and missing punctuation (`corrupt.py`, `repairs.py`).
3. **Recordings, for round d.** `sayrows.py` writes what a person would say, and `say.py` reads it aloud with the [Kokoro-82M](https://huggingface.co/hexgrad/Kokoro-82M) voice through [mlx-audio](https://github.com/Blaizzy/mlx-audio), without its GPL eSpeak fallback. KeyVox's Parakeet and Whisper Base models transcribe the recordings. `hear.py` keeps the recordings whose words match the message, and `hold.py` sets some aside as a test.
4. **Misheard words, for round d.** `garble.py` adds misheard, missing and half-said words to both kinds of rows.
5. **The app's cleanup.** Every spoken version goes through the app's own dictation cleanup, so the adapter is trained on the text it gets in the app.
6. **Training sets.** `mix.py` joins the new rows with long dictations and rows of the existing datasets. `topup.py` and `nudge.py` make the two short sets that follow the rounds.
7. **Addresses.** `drop_addresses.py` drops every row with an email address outside `example.com` and `example.org`, whether it is written or spoken, such as "name at domain dot com". Websites stay when they start with "www" or do not follow the word "at". It runs on the sets of `mix.py` before `topup.py` reads them, and on the set of `topup.py` before `nudge.py` reads it, because the existing datasets hold such addresses too.

The later rounds, `n` to `z`, add these steps. Casual uses `n`, `p`, `t`, `v`, `w` and `z`, and Polished also `y` and `r`:

1. **Rambling and strong feelings.** The teacher turns finished messages into the way a person would ramble them (`gen_ramble.py`), and writes messages with strong feelings and ordinary swearing (`gen_vent.py`), which go through `sayrows.py` or `gen_ramble.py`. `say.py` reads the rows of both aloud, and they are transcribed and cleaned up like the recordings above.
2. **Sound-alike words.** `swap_sound_alikes.py` swaps words of finished messages for ones that sound the same, such as "their" and "there". `sound_alikes.py` finds them in the [CMU Pronouncing Dictionary](https://github.com/cmusphinx/cmudict). The tool also reads three word lists:
   - `vocabulary`: KeyVox's own English vocabulary, the `vocabulary.txt` that `count_ngrams.py` in `Tools/KeyVoxLanguageModel` writes.
   - `names`: `Packages/KeyVoxLinguistics/Sources/KeyVoxLinguistics/Resources/capitalized_spellings_en.txt`.
   - `words`: the American words of SCOWL up to size 50, written by `scowl_words.sh` in `Tools/KeyVoxLanguageModel`.
3. **Finished answers.** `gather.py` picks one transcript of every recording and adds the sound-alike rows. The teacher then writes the Casual and Polished versions (`gen_finish.py`). It sees only the dictation and never the message behind it.
4. **Checks.** `check_answers.py` rejects an answer with a changed fact, lost or new swearing, a detail the speaker took back, leftover fillers or made-up words. In `verify_answers.py` the teacher reads every answer a second time. `sentence_breaks.py` removes the answers it rejects, and puts sentence breaks where the finished message has them.
5. **Swearing and amounts.** `gen_spots.py` writes messages that repeat a swear word on purpose, or hold an amount in a list or as a rate.
6. **Training sets.** `mix_answers.py` makes round `n`, and `topup_answers.py` makes rounds `p` and `t`. `forms.py` makes the special forms of `topup.py` for `last_forms.py`, which makes the short rounds `v`, `w` and `y`. `careful_set.py` makes round `r` of Polished.
7. **Last changes.** `contractions.py` keeps contractions in Polished. `balance_family.py` evens out family words, because the teacher writes "mother-in-law" far more often than "mother". `drop_refusals.py` drops rows where the teacher wrote about its own rules. `drop_addresses.py` runs on every finished set.

`answer_facts.py` and `row_filters.py` hold what these tools share. `verify_rewrites.py` lets the teacher check what an adapter wrote, to compare adapters.

Two steps run KeyVox itself and have no script here:

- Transcribing: one file per dictation model, with a row `{"id", "text"}` for each recording.
- The cleanup: `TranscriptionPostProcessor` in `KeyVoxCore`, in English, with paragraphs and lists on and an empty dictionary. Its result is added to each row as `base`.

### The last step

Both styles end with one long run on messages that a second teacher wrote. The finished messages are stored in `ModelTraining/datasets/shared/dictated-messages`, and `unpack_messages.py` turns them back and checks them.

1. **Situations.** The first teacher lists everyday situations, first names, places and brands (`gen_situations.py`), so the messages do not sound alike.
2. **Messages.** The second teacher, [Gemma 4 26B A4B](https://huggingface.co/lmstudio-community/gemma-4-26B-A4B-it-QAT-MLX-4bit) in 4-bit QAT form, does one small job at a time (`gen_messages.py`, with the texts of `message_prompts.py`): it writes a message, marks the slips a speaker would make, and writes the Polished version. `message_round.sh` runs a round of them.
3. **Rambling talk.** A teacher that punctuates while it writes falls back into written sentences. These rounds are written as one stream without punctuation, and get it in a second job.
4. **Checks.** `join_messages.py` drops messages with a wrong form (`message_faults.py`), slips that do not give the message back when they are taken out (`slip_marks.py`), and Polished versions that change a fact, a name or the voice.
5. **Punctuation.** The teacher goes over the punctuation of the finished texts once more. `punctuation_edits.py` uses its edits only where every word came back unchanged, and gives Polished the words back that show a feeling, such as "honestly" (`kept_feelings.py`).
6. **Short texts.** `cut_messages.py` cuts one to three sentences out of longer messages. `collected_sentences.py` picks sentences of the [Common Voice sentence collection](https://github.com/common-voice/common-voice/tree/main/server/data/en) that are right as they stand, so both styles learn to leave them alone.
7. **Dictations.** `write_as_heard.py` writes every message down as a recognizer would: two versions of a message and one more of a long one, one of a cut or a sentence, and some that are already right. The damage changes along a long message. `heard_messages.sh` does this for all rounds, with the seeds that were used.
8. **The app's cleanup.** It runs over `messages.jsonl` and `sentences.jsonl` as described above, and gives `messages.base.jsonl` and `sentences.base.jsonl`.
9. **Practice sets.** `practice_set.py` leaves out rows with a blocked word, an address, or seven words in a row of a test message, and adds rows of the earlier rounds. The run scripts call it with `rounds-sample`, the 21,000 rows that were drawn from the rounds.

`pack_messages.py` stores the finished messages, and leaves out rows with a blocked word or an address.

Settings:

- `gen_situations.py`: seed 5. `message_round.sh`: rounds 1 to 4 of `messages`, and 41 and 42 of `rambles`. A round's number gives its seeds.
- `collected_sentences.py`: seed 12, 15,000 sentences. Its result depends on the order of the source files.
- Rounds 1 to 4 were asked for slips with a shorter text, without the examples of single slips and without given correcting words. In round 1, a Polished version was asked for every message and slips for two in five, and in round 2 a Polished version for 2,112. The checks dropped some, so 2,274 of the 2,311 messages of round 1 and 2,039 of the 2,340 of round 2 have a Polished version. The manifest has the counts of every round.
- The six rows that `pack_messages.py` left out, and one sentence that was taken out by hand, were still there when the practice sets were made. The address check was narrower then: it now drops 13 more Casual and 6 more Polished rows.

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

Rounds `n` to `z`:

- `gen_ramble.py`: seed 71 with 6,000 of the finished messages, and seed 73 with 900 of those with strong feelings. `gen_vent.py`: seed 91, 2,200 messages, with one in ten set aside as a test.
- `swap_sound_alikes.py`: seed 81, 4,500 rows.
- `gather.py transcripts`: seed 44, with up to 6,000 recordings of the rambled messages, 2,600 of those with strong feelings, and 2,000 plain ones. `sayrows.py` wrote the plain ones with seed 64, and some of those with strong feelings with seed 66.
- `gen_spots.py`: seed 5 with 700 messages each of `swear`, `list` and `rate`, and seed 8 with 400 each of `echo` and `curse`. The second set starts with round `t`.
- `forms.py`: seed 5 for round `n`, from rounds `d` and `c`. Seeds 5 to 8 for the short rounds, from round `t` and round `d`.
- `mix_answers.py`: seed 5, with `--most-older` 7,000 for Casual and 4,500 for Polished. Round `n` was made before `sentence_breaks.py`. Round `t` draws on the same set made again after it, and it holds out other recordings.
- `topup_answers.py`: seed 3 for round `p` and 4 for round `t`. `last_forms.py`: seed 21. `careful_set.py`: seed 31, from round `t` after `contractions.py`, round `z` and the older rounds, then `balance_family.py` with seed 9.
- Round `v` was made before `last_forms.py` had questions with an opening such as "Hey," and spoken forms. The tool as it is now makes round `w` from the same rows.
- Round `y` is made like round `w`, but from the rows of round `t` after `contractions.py`. The changed rows and 500 rows with swearing were added to it.
- Round `z` joins two sets after `balance_family.py`: the round before it, with seed 6, and up to 500 rows of round `t` with family words, with seed 5.

### Validation messages

`mix.py` holds out one message in fifty. The message itself decides, so sets made with it hold out the same ones. A recording of several messages is left out when only some of them are held out. A validation answer that is also part of a training answer is removed. `topup.py` and `nudge.py` read the validation rows of round d with `--valid` and leave out every row that holds one of their answers.

The tracked sets are older than these checks, so their validation answers were practiced in other rounds:

| Validation answers of | Practiced in | Casual | Polished |
|---|---|---|---|
| Round c | round d | 208 of 400 | 198 of 374 |
| Round d | round c | 150 of 399 | 138 of 255 |
| Round d | top-up | 36 of 399 | 33 of 255 |
| Round d | nudge | 13 of 399 | not used |

`mix_answers.py` holds out one recording in forty instead, not one message. The same message can also be in another recording or an older round, and the tools after it do not check for these rows. The rounds from `t` on use the validation rows of the set that was made again, which are stored with round `t`:

| Validation answers of | Practiced in | Casual | Polished |
|---|---|---|---|
| Round n | round n | 39 of 254 | 23 of 222 |
| Round n | round t | 155 of 254 | 153 of 222 |
| Round t | round n | 231 of 240 | 199 of 200 |
| Round t | round t | 45 of 240 | 24 of 200 |

Both tables count answers with the same words. Longer training answers hold a few more of them. The README of each run says from which step its validation loss is no longer a result on unseen messages.

### Blocked words

`build.py`, `sayrows.py`, `gather.py` and `topup_answers.py` leave out every finished, spoken or Polished text with a word from the file given with `--blocked-words`. The file holds plain words or regular expressions, one per line. An expression has to match all the letters of a word, with case and accents folded. The file that `Tools/KeyVoxTypingModels/offensive_words.py` writes works as it is.

The option does not cover words that come in later, from the transcriptions, `garble.py` or the existing datasets.

### Test messages

`mix.py`, `topup.py` and the tools of the later rounds leave out new rows that share a run of five words with a message in `--test-files`. With `--loose-test-files` it takes seven, for test messages made of everyday phrases. The test files are not in the repository.

Round c was made before two of the three test files existed, and it holds many of the messages that `hold.py` later set aside. The top-up set draws on round c. Results on the recorded test are therefore not results on unseen messages.

### Corrected after training

Both adapters were trained on data from before these corrections. The tracked rows with such a fault are corrected or dropped, but sets that are made again with the tools differ a little from the ones trained on:

- `sentence_breaks.py` could replace the first letter of a word with a quotation mark. One answer of Polished round `t` had this.
- `write_as_heard.py` could take a word out of the dictation and the Casual text but leave it in the Polished one, when the two wrote it with different capitals. Nine of the rows it wrote for the last step had this. They are not stored.
- `kept_feelings.py` could put a feeling word back without the space after it, or leave the wrong capital behind it. One Polished version of the stored messages had this.
- `drop_addresses.py` did not see an address whose domain has no dot. Three different Polished rows of rounds `n` to `z` held one, and were dropped.
- `balance_family.py` could change "in" and a longer word that starts with "law", and "in law school". No tracked row has this.
- `contractions.py` could shorten a verb after a question word that needs its full form. No tracked row has this.

## Training

The run scripts do every step from the tracked data to the app's file:

1. `unpack_dataset.py` unpacks and checks the data.
2. `dequant.py` writes the weights of the app's Q4_K_M file as a model folder, and `to_bfloat16.py` converts it to the precision training runs in. The adapter then learns against the model it runs with.
3. MLX LoRA trains each round with the configs of the run. `blend.py` averages the effect of two adapters and fits the result back into rank 16.
4. `practice_set.py` makes the practice set of the last step from the cleaned dictations.
5. `widen_adapter.py` gives the adapter of the rounds a rank of 32 at three quarters of its strength, without changing what it does. `train_adapter.py` trains it on the practice set in one run. Its batches hold texts of like length (`training_batches.py`), and it saves a running average of the weights.
6. `squeeze_adapters.py` blends that run with the adapter it started from, half and half for Casual and one quarter to three for Polished, and fits the result into rank 24.
7. `export_adapter.sh` writes the f16 GGUF file with `runs/polished/alpha-028/scripts/export_runtime_adapter.py`. Its strength is 384, rank times scale, as trained.

Install `requirements.txt` first. `say.py` also needs `mlx-audio`, `misaki`, `num2words`, `spacy` and its `en_core_web_sm` model.
