"""Rank complete observed alternatives using only phone evidence and corpus counts."""
from functools import lru_cache
from itertools import groupby, product
from math import log2

from phones import streams
from rules import change, shape
from similarity import distance
from table import LIMIT


def evidence(left, right, a, b, rules):
    if left & right:
        return (0, 0)
    best = None
    for x, y in product(left, right):
        edit = change(x, y)
        if edit and (support := rules.get((a, b, *edit))):
            rank = (distance(x, y), -support)
            if best is None or rank < best:
                best = rank
    return best


def retain(heard, choices, counts):
    # Keep the best exact match. Otherwise let a frequent close alternative
    # compete with rare exact readings. Costs and priors are in bits.
    def rank(target):
        cost, negative_support = choices[target]
        prior = 3 if cost == 0 else log2(-negative_support)
        case_penalty = int(heard[0].isupper() != target[0].isupper())
        score = log2(1 + counts[target]) + prior - cost / 40
        if cost:
            score -= 2 * case_penalty
        return (-score, cost, case_penalty, target)

    ordered = sorted(choices, key=rank)
    exact = next((s for s in ordered if choices[s][0] == 0), None)
    if exact:
        ordered.remove(exact)
        ordered.insert(0, exact)
    return ordered[:LIMIT]


def groups(pairs, lexicon, rules):
    """Score sorted neighbor rows, keeping only one source's edges at a time."""
    @lru_cache(maxsize=32768)
    def info(span):
        words = span.split()
        return streams(words, lexicon), shape(words)

    for (heard, count), edges in groupby(pairs, key=lambda row: row[0]):
        left, a = info(heard)
        choices = {}
        counts = {}
        for _, (target, frequency) in edges:
            right, b = info(target)
            rank = evidence(left, right, a, b, rules)
            if rank is not None:
                choices[target] = rank
                counts[target] = frequency
        if choices:
            yield heard, count, retain(heard, choices, counts)
