"""Pronunciation costs for rule learning and candidate ranking. Cost units are hundredths of a full phone edit."""
from functools import lru_cache

# Height and backness bins, including the starting positions of diphthongs.
VOWELS = {p: (height, back) for height, row in enumerate((
    ("IY", "", "UW"), ("IH", "ER", "UH"), ("EY", "AH", "OW"),
    ("EH", "", "OY"), ("AE", "AY AW", "AA"),
)) for back, cell in enumerate(row) for p in cell.split()}
CONSONANTS = {
    "labial-stop": "P B", "coronal-stop": "T D", "velar-stop": "K G",
    "labial-fricative": "F V", "dental-fricative": "TH DH", "sibilant": "S Z",
    "postalveolar": "SH ZH", "affricate": "CH JH", "aspirate": "HH",
    "nasal": "M N NG", "liquid": "L R", "glide": "W Y",
}
FAMILY = {p: name for name, phones in CONSONANTS.items() for p in phones.split()}
FAMILY.update({p: ("front", "central", "back")[back] for p, (_, back) in VOWELS.items()})
WEAK = {"IH", "AH", "ER"}
PHONES = tuple(sorted(FAMILY))


def substitution(a, b):
    if a == b:
        return 0
    if a in VOWELS and b in VOWELS:
        if a in WEAK and b in WEAK:
            return 25
        h, x = VOWELS[a]
        k, y = VOWELS[b]
        return min(85, 20 + 10 * abs(h - k) + 20 * abs(x - y))
    if FAMILY[a] == FAMILY[b]:
        return 35 if FAMILY[a] in ("nasal", "liquid", "glide") else 25
    if FAMILY[a].endswith("stop") and FAMILY[b].endswith("stop"):
        return 65
    return 100


def elision(p):
    if p in WEAK or FAMILY[p] == "aspirate":
        return 40
    if FAMILY[p] in ("coronal-stop", "sibilant", "nasal", "liquid", "glide"):
        return 60
    return 85


@lru_cache(maxsize=65536)
def distance(left, right):
    """Minimum edit cost, with a single charge for adjacent duplicate phones."""
    prev = [0]
    for j, b in enumerate(right):
        prev.append(prev[-1] + (15 if j and b == right[j - 1] else elision(b)))
    for i, a in enumerate(left):
        drop = 15 if i and a == left[i - 1] else elision(a)
        row = [prev[0] + drop]
        for j, b in enumerate(right):
            add = 15 if j and b == right[j - 1] else elision(b)
            row.append(min(prev[j] + substitution(a, b), prev[j + 1] + drop, row[-1] + add))
        prev = row
    return prev[-1]


def close(left, right):
    # At most one full phone per three, allowing a weak phone in very short spans.
    return distance(left, right) <= max(60, 35 * max(len(left), len(right)))
