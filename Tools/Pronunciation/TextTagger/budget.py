"""Limit the mapped TSV after ranking, charging every UTF-8 byte once."""
from math import log2

# Reserve the upper weight estimate and the tokenizer before Phase 4 profiling.
TABLE_BYTES = 20_000_000 - 19_000_000 - 500_000
SEARCH_FLOOR = 6.5


def utility(a, b, width):
    # Log corpus support on both sides, with a charge for the larger field.
    return min(a, b) + (a + b) / 2 - width / 6


def upper_bound(heard, target, counts):
    return utility(log2(1 + counts[heard]), log2(1 + counts[target]),
                   max(len(heard.encode()), len(target.encode())))


def search_inventory(counts):
    # Even a first-place match to the most frequent possible counterpart
    # cannot exceed this bound. Check the cutoff after filling the file.
    maximum = log2(1 + max(counts.values()))
    return {s: n for s, n in counts.items()
            if utility(log2(1 + n), maximum, len(s.encode())) >= SEARCH_FLOOR}


def compact(table, counts, limit=TABLE_BYTES, floor=None, penalties=None):
    def priority(heard, target, position):
        # Favor frequent sequences on both sides. A lower-ranked alternative
        # competes with the first choice of another span.
        mismatch = heard[0].isupper() != target[0].isupper()
        case_cost = 4 * mismatch + 2 * (heard.isupper() != target.isupper())
        phone_cost = penalties[heard][target] if penalties is not None else 0
        return upper_bound(heard, target, counts) - log2(position + 1) - case_cost - phone_cost

    order = sorted((-priority(h, t, i), h, i) for h, targets in table.items()
                   for i, t in enumerate(targets))
    selected = {}
    for negative, heard, i in order:
        if floor is not None and -negative < floor:
            break
        target = table[heard][i]
        size = len(target.encode()) + 1
        if heard not in selected:
            size += len(heard.encode()) + 1
        if size <= limit:
            limit -= size
            selected.setdefault(heard, []).append(i)
    if floor is not None and limit > 1:
        raise ValueError("Insufficient candidates above the search floor")
    return {h: [table[h][i] for i in sorted(indices)] for h, indices in selected.items()}
