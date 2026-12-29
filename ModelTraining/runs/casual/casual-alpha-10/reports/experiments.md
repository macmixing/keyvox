# What Was Tried For The Last Step

How `cas-f3` was chosen, and what was measured and dropped. The test messages are 840 in two sets of 480 and 360, and new practice rows that overlap one are left out. "Fixes" are the word, capital and punctuation changes that an answer still needs for every 100 words, so lower is better.

## All 840 messages

| Adapter | Fixes | Fixes in long dictations |
|---|---|---|
| `cas-z`, the earlier rounds | 9.2 | 12.0 |
| `cas-k3`, the last run on its own | 8.2 | 9.7 |
| Half `cas-z`, half `cas-k3` (`cas-h3`) | **7.8** | **9.5** |
| One run that trained both styles together | 9.7 | 12.3 |
| Average of three runs: 40% `cas-z`, 20% an earlier try, 40% `cas-k3` | 7.8 | 9.6 |

## Each set

"Ready" answers need no fix at all. "Facts" is the share of answers with every detail that must be kept.

| Adapter | Ready | Fixes | Facts |
|---|---|---|---|
| `cas-h3`, rank 32 | 69.2% and 57.5% | 6.2 and 9.3 | 86.9% and 82.5% |
| `cas-f3`, rank 24, before half precision | 70.4% and 58.6% | 6.1 and 9.4 | 87.3% and 82.5% |
| More training on judged answers | 67.7% and 55.0% | 6.2 and 9.0 | 84.2% and 80.6% |
| Training against its own mistakes | 65.8% and 58.1% | 6.3 and 9.3 | 82.9% and 76.9% |
| A smaller adapter, taught by the full one | 64.8% and 52.8% | 6.8 and 9.5 | 81.9% and 79.4% |

## Dropped

- **Both styles in one run.** It did not beat the earlier rounds.
- **The average of three runs.** For Casual it was as good as the blend of two, but the same recipe broke Polished.
- **Training against its own mistakes.** Every row held the right answer and a wrong one that the adapter had written. It started from the average of three runs, which kept 85.4% and 80.6% of the facts. It needed slightly fewer fixes, but lost details and in a few answers the "no" that gives a sentence its meaning.
- **More training on judged answers.** The teacher read 60,000 practice answers beside the adapter's own and picked the better one, and the adapter was trained on those. Fixes went down a little, but fewer answers were ready and more facts were lost.
- **A smaller adapter.** At rank 16, the size of the rounds before, `cas-h3` keeps 72% of its effect. It was then taught with 59,590 answers of the full one, and still lost facts. Rank 24 in half precision keeps 89%, and its file is smaller than rank 16 in full precision.
