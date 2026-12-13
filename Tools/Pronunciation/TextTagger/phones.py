"""English stress-free sound streams and bounded, directed phone-class edits."""
from itertools import product

from inputs import key

# Low-back merger. Keep diphthongs distinct.
MERGERS = {"AO": "AA"}


def normalized(readings):
    return {tuple(MERGERS.get(p, p) for p in (ph.rstrip("012") for ph in reading))
            for reading in readings}


def supported(span, generated, lexicon):
    """All-caps OOVs require a separate letter-name reading."""
    return not any(w.isupper() and key(w) in generated and w not in lexicon for w in span)


def lookup(word, lexicon):
    return word if word in lexicon else key(word)


def streams(span, lexicon):
    variants = [lexicon.get(lookup(word, lexicon), ()) for word in span]
    return {sum(parts, ()) for parts in product(*variants)}
