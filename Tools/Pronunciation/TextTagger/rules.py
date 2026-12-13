"""Learn bounded phone-class changes, independent of any spelling or word identity."""
from collections import Counter
from difflib import SequenceMatcher
from itertools import product

from phones import streams, supported
from similarity import CONSONANTS, FAMILY, PHONES, close, distance

MAX_BLOCK = 4
CLASSES = {family: "".join(chr(65 + i) for i, p in enumerate(PHONES) if FAMILY[p] == family)
           for family in set(FAMILY.values())}
SYMBOL = {p: chr(65 + i) for i, p in enumerate(PHONES)}


VOICE = {}
for family, members in CONSONANTS.items():
    if family not in {"liquid", "glide"} and len(members.split()) == 2:
        VOICE.update(zip(members.split(), ("unvoiced", "voiced")))
for label in set(VOICE.values()):
    CLASSES[label] = "".join(SYMBOL[p] for p in VOICE if VOICE[p] == label)


COPY = "unchanged"
CLASSES[COPY] = "*"


def shape(span):
    return (len(span) > 1) * 2 + int(any("'" in w or "’" in w for w in span))


def change(a, b):
    """Factor out unchanged sound at both ends, even across a word boundary."""
    i = 0
    while i < min(len(a), len(b)) and a[i] == b[i]:
        i += 1
    j = 0
    while i + j < min(len(a), len(b)) and a[-1-j] == b[-1-j]:
        j += 1
    x, y = a[i:len(a)-j], b[i:len(b)-j]
    if not close(a, b):
        return None
    if max(len(x), len(y)) > MAX_BLOCK:
        # Two separated changes may straddle a word boundary. Store no phones or
        # length from the unchanged run. It must match exactly at retrieval.
        u, v, n = SequenceMatcher(None, x, y, autojunk=False).find_longest_match()
        if n < 2 or max(len(x), len(y)) - n > MAX_BLOCK:
            return None
        def blocks(seq, offset):
            return (*map(FAMILY.get, seq[:offset]), COPY, *map(FAMILY.get, seq[offset + n:]))
        return (bool(i), bool(j), blocks(x, u), blocks(y, v))
    # A rewrite with no outer context must still preserve a phone within the block.
    if not (i or j or set(x).intersection(y)):
        return None
    if (len(x) == len(y) == 1 and x[0] in VOICE and FAMILY[x[0]] == FAMILY[y[0]]):
        return (bool(i), bool(j), (VOICE[x[0]],), (VOICE[y[0]],))
    return (bool(i), bool(j), tuple(map(FAMILY.get, x)), tuple(map(FAMILY.get, y)))


def learn(rows, lexicon, generated=frozenset()):
    counts = Counter()
    for row in rows:
        heard, intended = row["heard"], row["intended"]
        if not all(supported(s, generated, lexicon) for s in (heard, intended)):
            continue
        left, right = streams(heard, lexicon), streams(intended, lexicon)
        if not left or not right or left & right:
            continue
        pairs = [(distance(a, b), rule) for a, b in product(left, right)
                 if (rule := change(a, b)) is not None]
        if pairs:
            best = min(cost for cost, _ in pairs)
            counts.update({(shape(heard), shape(intended), *rule)
                           for cost, rule in pairs if cost == best})
    return counts


def encode(stream):
    return "".join(map(SYMBOL.get, stream))


def masks(block):
    return ",".join(CLASSES[c] for c in block) or "-"
