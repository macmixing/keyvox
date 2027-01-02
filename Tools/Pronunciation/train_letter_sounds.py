#!/usr/bin/env python3
"""Learn the letter-to-sound rules that pronounce a word the lexicon has no phonemes for.

Each row of the output is a letter in its surroundings, a tab, and the phonemes that letter stands
for there, which may be none. A word's edge is written as "^" before it and "$" after it. The
letter sits in the middle, or just before the middle when the row has an even length. The widest row
that fits a letter applies, so a row is written only where it differs from the narrower one.

The rules come from the real phoneme rows of the bundled lexicon, which derive from CMUdict. Rows
whose letters hold a term of the pinned English exclusion list or spell a hashed word are left out. The
same lexicon always gives the same bytes."""

import argparse
import math
import re
import tempfile
from collections import Counter, defaultdict
from multiprocessing import Pool
from pathlib import Path

from filter_words import HASHED_WORDS, exclusion_matcher, hashes, letter_form, word_hash

ROOT = Path(__file__).resolve().parents[2]
RESOURCES = ROOT / Path(__file__).with_name("resource-path.txt").read_text(encoding="utf-8").strip()
PHONEMES = frozenset(
    "AA AE AH AO AW AY B CH D DH EH ER EY F G HH IH IY JH K L M N NG OW OY P R S SH T TH UH UW V W Y Z ZH"
    .split())
LETTERS = "abcdefghijklmnopqrstuvwxyz"
WORD = re.compile("[a-z]{2,}")
# Starts the note some lexicon rows end with.
NOTE = "#"
# How many letters before and after the letter itself, from the narrowest to the widest.
CONTEXTS = [(0, 0), (0, 1), (1, 1), (1, 2), (2, 2), (2, 3), (3, 3), (3, 4), (4, 4)]
WIDEST = CONTEXTS[-1][0]
# How many more words a wider row must explain than the narrower one it replaces.
MINIMUM_GAIN = 2
ALIGNMENT_ROUNDS = 5
# The first rounds only have to find the rough letter and phoneme pairs.
ROUGH_ROUNDS = 2
ROUGH_STRIDE = 4
MOST_PHONEMES_PER_LETTER = 2
SILENT_LETTER_SEED = 3000
UNSEEN_COUNT = 1e-4
# Costs are whole numbers, this many to a unit.
COST_SCALE = 10**9


def pronunciations(lexicon: Path) -> dict[str, tuple[str, ...]]:
    """The words with real phonemes. The other rows hold consonant signatures."""
    words = {}
    for row in lexicon.read_text(encoding="utf-8").splitlines():
        word, _, signature = row.partition("\t")
        phonemes = tuple(signature.split("-"))
        if NOTE in phonemes:
            phonemes = phonemes[:phonemes.index(NOTE)]
        if WORD.fullmatch(word) and phonemes and PHONEMES.issuperset(phonemes):
            words[word] = phonemes
    return words


def align(word: str, phonemes: tuple[str, ...], costs: dict) -> list[tuple[str, ...]] | None:
    """The cheapest way to hand every phoneme to a letter, in order."""
    count = len(phonemes)
    best = [0] + [math.inf] * count
    taken = []
    for letter in word:
        letter_costs, unseen = costs[letter]
        following = [math.inf] * (count + 1)
        choice = [0] * (count + 1)
        for position, cost in enumerate(best):
            if cost == math.inf:
                continue
            for size in range(min(MOST_PHONEMES_PER_LETTER, count - position) + 1):
                total = cost + letter_costs.get(phonemes[position:position + size], unseen)
                if total < following[position + size]:
                    following[position + size] = total
                    choice[position + size] = size
        best = following
        taken.append(choice)
    if best[count] == math.inf:
        return None
    sounds = []
    position = count
    for choice in reversed(taken):
        size = choice[position]
        sounds.append(phonemes[position - size:position])
        position -= size
    return sounds[::-1]


def align_all(job: tuple[list, dict]) -> list:
    rows, costs = job
    return [(word, align(word, phonemes, costs)) for word, phonemes in rows]


def cost_of(share: float) -> int:
    """Whole, so that alignments of equal cost tie exactly. Otherwise the noise of adding fractions
    picks one, and a few words more or less in the lexicon change which letter of a double is silent."""
    return round(-math.log(share) * COST_SCALE)


def costs_from(counts: Counter) -> dict:
    """The cost of each letter and phoneme pair."""
    totals = Counter()
    for (letter, _), count in counts.items():
        totals[letter] += count
    costs = {letter: ({}, cost_of(UNSEEN_COUNT / max(1, totals[letter]))) for letter in LETTERS}
    for (letter, sounds), count in counts.items():
        costs[letter][0][sounds] = cost_of(count / totals[letter])
    return costs


def alignments(words: dict[str, tuple[str, ...]], processes: int) -> dict[str, list[tuple[str, ...]]]:
    counts = Counter({(letter, ()): SILENT_LETTER_SEED for letter in LETTERS})
    for word, phonemes in words.items():
        for index, phoneme in enumerate(phonemes):
            middle = min(len(word) - 1, index * len(word) // len(phonemes))
            for position in range(max(0, middle - 1), min(len(word), middle + 2)):
                counts[word[position], (phoneme,)] += 1
    rows = sorted(words.items())
    aligned = {}
    with Pool(processes) as pool:
        for round_number in range(ALIGNMENT_ROUNDS):
            used = rows[::ROUGH_STRIDE] if round_number < ROUGH_ROUNDS else rows
            costs = costs_from(counts)
            jobs = [(used[part::processes], costs) for part in range(processes)]
            aligned = {word: sounds for part in pool.map(align_all, jobs) for word, sounds in part if sounds}
            counts = Counter(pair for word, sounds in aligned.items() for pair in zip(word, sounds))
    return dict(sorted(aligned.items()))


def surroundings(padded: str, index: int, context: tuple[int, int]) -> str:
    before, after = context
    return padded[index - before:index + after + 1]


def pad(word: str) -> str:
    return "^" * WIDEST + word + "$" * WIDEST


def narrower(row: str, context: tuple[int, int]) -> list[str]:
    """The rows that apply where `row` is missing, from the widest to the narrowest."""
    return [surroundings(row, context[0], smaller)
            for smaller in reversed(CONTEXTS[:CONTEXTS.index(context)])]


def rules_from(
    aligned: dict[str, list[tuple[str, ...]]],
    excluded: re.Pattern,
    hashed: frozenset[str] = frozenset(),
) -> dict[str, tuple[str, ...]]:
    rules = {}
    for context in CONTEXTS:
        seen = defaultdict(Counter)
        for word, sounds in aligned.items():
            padded = pad(word)
            for index, sound in enumerate(sounds):
                seen[surroundings(padded, index + WIDEST, context)][sound] += 1
        for row, counts in sorted(seen.items()):
            sound, count = min(counts.items(), key=lambda item: (-item[1], item[0]))
            fallback = next((rules[smaller] for smaller in narrower(row, context) if smaller in rules), None)
            if fallback is not None and (sound == fallback or count - counts[fallback] < MINIMUM_GAIN):
                continue
            letters = letter_form(row)
            if excluded.search(letters) or word_hash(letters) in hashed:
                continue
            rules[row] = sound
    return rules


def pronounce(word: str, rules: dict[str, tuple[str, ...]]) -> tuple[str, ...]:
    padded = pad(word)
    sounds = []
    for index in range(WIDEST, WIDEST + len(word)):
        rows = (surroundings(padded, index, context) for context in reversed(CONTEXTS))
        sounds += next(rules[row] for row in rows if row in rules)
    return tuple(sounds)


def phoneme_errors(expected: tuple[str, ...], actual: tuple[str, ...]) -> int:
    previous = list(range(len(actual) + 1))
    for count, phoneme in enumerate(expected, 1):
        current = [count]
        for index, other in enumerate(actual):
            current.append(min(current[index] + 1, previous[index + 1] + 1, previous[index] + (phoneme != other)))
        previous = current
    return previous[-1]


def report_accuracy(
    words: dict, excluded: re.Pattern, hashed: frozenset[str], processes: int, stride: int
) -> None:
    """How well rules learned without every `stride`th word pronounce those words."""
    held = dict(sorted(words.items())[::stride])
    learned = {word: words[word] for word in words if word not in held}
    rules = rules_from(alignments(learned, processes), excluded, hashed)
    spoken = {word: pronounce(word, rules) for word in held}
    errors = sum(phoneme_errors(held[word], spoken[word]) for word in held)
    exact = sum(held[word] == spoken[word] for word in held)
    print(f"held-out words: {len(held)}, phoneme errors {errors / sum(map(len, held.values())):.2%}, "
          f"exact {exact / len(held):.2%}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("output", type=Path, nargs="?", default=RESOURCES / "letter-sounds-v1.tsv")
    parser.add_argument("--lexicon", type=Path, default=RESOURCES / "lexicon-v1.tsv")
    parser.add_argument("--hashed-words", type=Path, default=RESOURCES / HASHED_WORDS)
    parser.add_argument("--processes", type=int, default=4)
    parser.add_argument("--report-accuracy", type=int, metavar="STRIDE",
                        help="instead of writing rules, hold out every STRIDEth word and score them")
    arguments = parser.parse_args()
    words = pronunciations(arguments.lexicon)
    hashed = hashes(arguments.hashed_words)
    with tempfile.TemporaryDirectory() as directory:
        excluded = exclusion_matcher(Path(directory))
    if arguments.report_accuracy:
        report_accuracy(words, excluded, hashed, arguments.processes, arguments.report_accuracy)
        return
    rules = rules_from(alignments(words, arguments.processes), excluded, hashed)
    rows = [f"{row}\t{'-'.join(sounds)}\n" for row, sounds in sorted(rules.items())]
    arguments.output.write_text("".join(rows), encoding="utf-8")
    print(f"wrote {arguments.output}: {len(rows)} rules from {len(words)} words")


if __name__ == "__main__":
    main()
