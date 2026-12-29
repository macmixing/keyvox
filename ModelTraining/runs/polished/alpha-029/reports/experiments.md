# What Was Tried For The Last Step

How `pol-g3` was chosen, and what was measured and dropped. The test messages are 840 in two sets of 480 and 360, and new practice rows that overlap one are left out. "Fixes" are the word, capital and punctuation changes that an answer still needs for every 100 words, so lower is better.

## The share of the last run

| Adapter | Ready | Fixes | Failed live Polished tests | Exact matches with earlier rows |
|---|---|---|---|---|
| `alpha-028`, the adapter before this one | 32.1% | 18.9 | 0 | 71.5% |
| Half `pol-y5`, half `pol-k3`, at rank 24 (`pol-f3`) | 60.6% | 8.7 | 7 | 65.4% |
| 75% `pol-y5`, 25% `pol-k3`, at rank 24 (`pol-g3`) | **61.9%** | **8.2** | **0** | **72.4%** |

"Ready" and "Fixes" are on all 840 messages. "Ready" answers need no fix at all. The live tests are the opt-in ones of this repository. The earlier rows are 214 from the validation and test sets of earlier Polished adapters.

`pol-f3` was going to be the adapter. In short lines it left "ain't", "gonna", "lemme" and the fillers of a list as they were, which the 840 messages did not show. More of the earlier rounds brought that back, but not evenly: with 65% of them, 35 and 39 cases failed at the two ranks that were tried. With 75% at rank 24 and with 85% at rank 32, none did.

The tables below were measured before that, with half and half as the choice.

## All 840 messages

| Adapter | Fixes | Fixes in long dictations |
|---|---|---|
| `pol-y5`, the earlier rounds | 9.6 | 11.6 |
| `pol-k3`, the last run on its own | 9.7 | 11.7 |
| Half `pol-y5`, half `pol-k3` (`pol-h3`) | **8.5** | **10.9** |
| One run that trained both styles together | 11.0 | 13.7 |
| Average of three runs: 40% `pol-y5`, 20% an earlier try, 40% `pol-k3` | 15.2 | 18.0 |

## Each set

"Facts" is the share of answers with every detail that must be kept.

| Adapter | Ready | Fixes | Facts |
|---|---|---|---|
| `pol-h3`, rank 32 | 67.5% and 54.2% | 7.0 and 10.2 | 85.4% and 79.4% |
| `pol-f3`, rank 24, before half precision | 66.2% and 53.1% | 7.5 and 10.3 | 85.8% and 80.8% |
| `pol-h3` at rank 16, first set only | 37.5% | 14.5 | 66.9% |

## Dropped

- **Half and half.** It wrote the test messages well, but lost slang fixes that Polished had before.
- **Both styles in one run.** It was worse than the earlier rounds.
- **The average of three runs.** It broke Polished, although two of the runs work well together.
- **Training against its own mistakes, and more training on judged answers.** Both were measured on Casual, where they lost facts, so neither was finished for Polished. `ModelTraining/runs/casual/casual-alpha-10/reports/experiments.md` has the numbers.
- **A smaller adapter.** At rank 16, the size of the rounds before, `pol-h3` keeps 73% of its effect and falls apart. It was then taught with answers of the full one, but Casual had already lost facts that way, so the result was not used. Rank 24 in half precision keeps 90%, and its file is smaller than rank 16 in full precision.
