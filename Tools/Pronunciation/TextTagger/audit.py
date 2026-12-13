"""Independent phone overlap for evaluation only. No candidate rules or ranking inputs."""
from itertools import product

from inputs import key
from lexicon import dictionary
from pins import WORK
from pronunciations import letter_names, predict, spell
from similarity import CONSONANTS, VOWELS


def readings(rows):
    with (WORK / "lexicon.tsv").open() as source:
        base = dictionary(source)
    names = letter_names(base)
    generated = set((WORK / "oov.txt").read_text().splitlines())
    vocab = {w for row in rows for side in ("heard", "intended") for w in row[side]}
    # Decide from dictionary provenance before adding any other audit spelling.
    initials = {w: spell(w, names) for w in vocab
                if w.isupper() and (key(w) in generated or key(w) not in base)}
    base.update(predict({key(w) for w in vocab if not w.isupper() and key(w) not in base}))
    base.update(initials)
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
