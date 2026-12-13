"""Independent phone overlap for evaluation only. No candidate rules or ranking inputs."""
from itertools import product

from pronunciations import panel_lexicon
from similarity import CONSONANTS, VOWELS


def readings(rows):
    base = panel_lexicon(rows)
    # Preserve the low-back distinction here, independently of the table merger.
    return {w: {tuple(p.rstrip("012") for p in variant) for variant in variants}
            for w, variants in base.items()}


# Order-preserving overlap gives full credit to identical phones and half to
# related ones. Unmatched material contributes only to the denominator.
MANNER = {p: family.split("-")[-1] for family, group in CONSONANTS.items() for p in group.split()}
VOWEL_POSITION = {**VOWELS, "AO": (3, 2)}


def credit(a, b):
    if a == b:
        return 2
    if a in VOWEL_POSITION and b in VOWEL_POSITION:
        height, back = VOWEL_POSITION[a]
        other_height, other_back = VOWEL_POSITION[b]
        return int(abs(height - other_height) + abs(back - other_back) <= 2)
    return int(a in MANNER and MANNER[a] == MANNER.get(b))


def overlap(left, right):
    previous = [0] * (len(right) + 1)
    for a in left:
        current = [0]
        for i, b in enumerate(right):
            current.append(max(previous[i + 1], current[i], previous[i] + credit(a, b)))
        previous = current
    return previous[-1] / (len(left) + len(right))


def classify(left, right):
    if not left or not right:
        return "unknown"
    if left & right:
        return "exact"
    return "near" if any(overlap(a, b) >= 2 / 3 for a, b in product(left, right)) else "outside"
