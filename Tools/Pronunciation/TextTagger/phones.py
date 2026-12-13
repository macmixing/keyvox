"""English stress-free sound streams and bounded, directed phone-class edits."""
from collections import Counter
from itertools import product

from inputs import key

# Low-back merger. Keep diphthongs distinct.
MERGERS = {"AO": "AA"}
VOWELS = ("IY IH EY EH AE", "UW UH OW AA")
VOICING = ("P B", "T D", "K G", "F V", "TH DH", "S Z", "SH ZH", "CH JH")
CLASSES = {
    "coronal-stop": "T D", "labial-stop": "P B", "velar-stop": "K G",
    "sibilant": "S Z SH ZH", "dental": "TH DH", "labiodental": "F V",
    "glottal": "HH", "nasal": "M N NG", "liquid": "L R", "glide": "W Y",
    "affricate": "CH JH", "reduced": "AH IH ER",
}
ELIDABLE = {p: name for name, group in CLASSES.items() for p in group.split()}
PAIRS = {}
for family in VOWELS:
    series = family.split()
    for a, b in zip(series, series[1:]):
        PAIRS[a, b] = "vowel-lower"
        PAIRS[b, a] = "vowel-raise"
for pair in VOICING:
    a, b = pair.split()
    PAIRS[a, b] = "voice"
    PAIRS[b, a] = "devoice"


SUBSTITUTIONS = {}
for (left, right), rule in PAIRS.items():
    SUBSTITUTIONS.setdefault(left, []).append((right, rule))


def normalized(readings):
    return {tuple(MERGERS.get(p, p) for p in (ph.rstrip("012") for ph in reading))
            for reading in readings}


def supported(span, generated):
    """An ordinary spelling prediction cannot establish an initialism reading."""
    return not any(w.isupper() and key(w) in generated for w in span)


def streams(span, lexicon):
    variants = [lexicon.get(key(word), ()) for word in span]
    return {sum(parts, ()) for parts in product(*variants)}


def edits(stream):
    """One substitution or elision. Insertions use the reverse deletion index."""
    for i, phone in enumerate(stream):
        before, after = stream[:i], stream[i + 1:]
        if phone in ELIDABLE:
            position = "initial" if not before else "medial" if after else "final"
            previous = ELIDABLE.get(before[-1], "vowel") if before else "edge"
            yield before + after, f"drop-{ELIDABLE[phone]}-{position}-{previous}"
        for right, rule in SUBSTITUTIONS.get(phone, ()):
            yield before + (right,) + after, rule


def reduction(rule, heard, intended):
    # The short form must actually be a contraction.
    if rule.startswith("drop-") and "'" in intended:
        return "contract-" + rule[5:]
    if rule.startswith("add-") and "'" in heard:
        return "expand-" + rule[4:]
    return rule


def learn(rows, lexicon, generated=frozenset()):
    counts = Counter()
    for row in rows:
        if not all(supported(row[k], generated) for k in ("heard", "intended")):
            continue
        left, right = (streams(row[k], lexicon) for k in ("heard", "intended"))
        if not left or not right or left & right:
            continue
        evidence = {rule for src in left for dst, rule in edits(src) if dst in right}
        evidence.update("add-" + rule[5:] for src in right for dst, rule in edits(src)
                        if rule.startswith("drop-") and dst in left)
        heard, intended = (key(" ".join(row[k])) for k in ("heard", "intended"))
        counts.update({reduction(rule, heard, intended) for rule in evidence})
    return counts
