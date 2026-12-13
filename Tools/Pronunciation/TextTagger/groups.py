"""Rank complete observed alternatives using only phone evidence and corpus counts."""
from collections import defaultdict
from functools import lru_cache
from itertools import product
from math import log2

from index import pairs
from phones import streams
from rules import change, shape
from similarity import distance

LIMIT = 8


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
        prior = 2 if cost == 0 else log2(1 - negative_support) / 2
        case_penalty = int(heard[0].isupper() != target[0].isupper())
        score = log2(1 + counts[target]) + prior - cost / 50
        return (-score, cost, case_penalty, target)

    ordered = sorted(choices, key=rank)
    exact = next((s for s in ordered if choices[s][0] == 0), None)
    if exact:
        ordered.remove(exact)
        ordered.insert(0, exact)
    return ordered[:LIMIT]


def groups(counts, lexicon, rules):
    @lru_cache(maxsize=32768)
    def info(span):
        words = span.split()
        return streams(words, lexicon), shape(words)

    edges = defaultdict(dict)
    for heard, target in pairs(list(counts), lexicon, rules):
        left, a = info(heard)
        right, b = info(target)
        rank = evidence(left, right, a, b, rules)
        if rank is not None:
            edges[heard][target] = rank
    return {heard: retain(heard, choices, counts) for heard, choices in edges.items()}
