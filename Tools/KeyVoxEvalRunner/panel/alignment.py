"""English word offsets, lexical anchors and complete substitution spans."""
import re

WORD = re.compile(r"[^\W_]+(?:['’][^\W_]+)*")


def key(text):
    return text.casefold().replace("’", "'")


def words(text):
    return [match.group() for match in WORD.finditer(text)]


def anchors(left, right):
    """Minimum word edits, preferring more exact matches on ties."""
    x, y = [list(map(key, seq)) for seq in (left, right)]
    table = [[(i + j, 0) for j in range(len(y) + 1)] for i in range(len(x) + 1)]
    steps = {}
    for i, a in enumerate(x, 1):
        for j, b in enumerate(y, 1):
            cost, negative_matches = table[i - 1][j - 1]
            candidates = [((cost + (a != b), negative_matches - (a == b)), (i - 1, j - 1))]
            for u, v in ((i - 1, j), (i, j - 1)):
                cost, negative_matches = table[u][v]
                candidates.append(((cost + 1, negative_matches), (u, v)))
            table[i][j], steps[i, j] = min(candidates)
    result = []
    i, j = len(x), len(y)
    while i and j:
        u, v = steps[i, j]
        if u < i and v < j and x[u] == y[v]:
            result.append((u, v))
        i, j = u, v
    return result[::-1]


def substitutions(left, right):
    """Half-open word ranges. Pure insertions and deletions are not confusions."""
    start = target = 0
    for i, j in [*anchors(left, right), (len(left), len(right))]:
        if i > start and j > target:
            yield (start, i, target, j)
        start, target = i + 1, j + 1


def gaps(text):
    matches = list(WORD.finditer(text))
    return [""] + [text[a.end():b.start()] for a, b in zip(matches, matches[1:])]


def ellipsis(gap):
    return "…" in gap or "..." in gap


def boundaries(heard, intended, raw, before, after, matches):
    """Use the neighboring anchors to bracket a split inside a substitution."""
    original = gaps(raw)
    source = dict(anchors(heard, words(raw)))
    aligned = dict(matches)
    for i, gap in enumerate(before):
        if gap.strip() not in (".", "!", "?"):
            continue
        position = source.get(i)
        if not position or original[position].strip() not in (".", "!", "?"):
            continue
        location = "seam" if "\n\n" in original[position] else "in_chunk"
        if i in aligned:
            j = aligned[i]
            if j and after[j].strip() in ("", ","):
                yield dict(fix="boundary", index=i, target=j, location=location,
                           action="replace_with_comma" if after[j].strip() else "remove")
        else:
            start = max((b + 1 for a, b in matches if a < i), default=0)
            end = next((b for a, b in matches if a > i), len(intended))
            region = after[start:end + 1]
            if not any(ellipsis(separator) for separator in region):
                yield dict(fix="boundary", index=i, target_range=[start, end],
                           location=location, action="judge")


def proposals(row, gold):
    """Propose edits for independent judgment. No phonetic inference here."""
    text = row["processedText"]
    raw = row["paragraphsText"]
    heard, intended = words(text), words(gold)
    before, after = gaps(text), gaps(gold)
    matches = anchors(heard, intended)
    yield from boundaries(heard, intended, raw, before, after, matches)
    for i, j in matches:
        if ellipsis(before[i]) or ellipsis(after[j]):
            continue
        a, b = heard[i], intended[j]
        if a.replace("’", "'") != b.replace("’", "'") and b.replace("’", "").replace("'", "").isalpha():
            if b.islower() or b.isupper() or b == b.capitalize():
                action = "lowercase" if b.islower() else "all_caps" if b.isupper() and len(b) > 1 else "capitalized"
                yield dict(fix="casing", index=i, target=j, heard=a, intended=b, action=action)
    for i, end, j, limit in substitutions(heard, intended):
        yield dict(fix="sound", index=i, target=j, heard=heard[i:end], intended=intended[j:limit])
