"""Rank complete observed alternatives using only phone evidence and corpus counts."""
from collections import defaultdict
from functools import lru_cache
from itertools import product
from math import log2

from budget import SEARCH_FLOOR, upper_bound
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


def penalty(rank):
    cost, negative_support = rank
    if cost == 0:
        return 0
    return 3 if negative_support <= -1 else 7


def groups(counts, lexicon, rules, penalties=None):
    @lru_cache(maxsize=32768)
    def info(span):
        words = span.split()
        return streams(words, lexicon), shape(words)

    edges = defaultdict(dict)
    for heard, target in pairs(list(counts), lexicon, rules):
        if penalties is not None and upper_bound(heard, target, counts) < SEARCH_FLOOR:
            continue
        left, a = info(heard)
        right, b = info(target)
        rank = evidence(left, right, a, b, rules)
        if rank is not None:
            edges[heard][target] = rank
    ranked = {}
    for heard, choices in edges.items():
        targets = retain(heard, choices, counts)
        ranked[heard] = targets
        if penalties is not None:
            # Prefer exact readings to direct edits, then pooled class evidence.
            penalties[heard] = {t: penalty(choices[t]) for t in targets}
    return ranked
