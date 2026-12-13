"""Gold labels and replay in final, zero-based heard word coordinates."""
from alignment import ellipsis
from phrases import spans

CASE = {"lowercase": str.lower, "capitalized": str.capitalize, "all_caps": str.upper}
GAP = {"remove": " ", "replace_with_comma": ", "}
TERMINALS = frozenset(".?!")
SEAM = "\n\n"


def before(text, parts, i):
    return text[parts[i-1][1] if i else 0:parts[i][0]]


def labelable(text, parts, i):
    return parts[i][2].replace("'", "").isalpha() and not ellipsis(before(text, parts, i))


def eligible(text, parts, i):
    word = parts[i][2]
    return labelable(text, parts, i) and (word.islower() or word.isupper() or word == word.capitalize())


def labels(text, parts, heard, boundaries, cases, sound):
    replaced = {i for start, end, _ in sound for i in range(start, end)}
    casing = []
    for i in range(len(parts)):
        gap = before(text, parts, i).strip()
        if i and gap in TERMINALS:
            boundaries.setdefault(i, "keep")
        active = i not in replaced and labelable(text, parts, i)
        casing.append(cases.get(i, "keep") if active else None)
    negatives = [[a, b] for a, b, _ in heard.matches(text, parts)
                 if all(i not in replaced and labelable(text, parts, i) for i in range(a, b))]
    seams = sorted(i for i in boundaries if before(text, parts, i).endswith(SEAM))
    return dict(text=text.replace(SEAM, " "), seams=seams, boundary=sorted(boundaries.items()),
                casing=casing, sound=sound, keep_original=negatives)


def paragraphs(row, lexicon):
    """Recover the paragraph variant for replay only. The encoder sees inline text."""
    text = row["text"]
    parts = list(spans(text, lexicon))
    for i in reversed(row["seams"]):
        start = parts[i][0]
        if text[start-1] != " " or before(text, parts, i).strip() not in TERMINALS:
            raise ValueError("Invalid paragraph seam")
        text = text[:start-1] + SEAM + text[start:]
    return text


def apply(row, lexicon, table, *, paragraph=False):
    text = paragraphs(row, lexicon) if paragraph else row["text"]
    parts = list(spans(text, lexicon))
    edits = []
    if len(parts) != len(row["casing"]):
        raise ValueError("Invalid casing alignment")
    for i, action in row["boundary"]:
        gap = before(text, parts, i)
        if not i or gap.strip() not in TERMINALS:
            raise ValueError("Invalid boundary")
        if action != "keep":
            edits.append((parts[i-1][1], parts[i][0], GAP[action]))
    for (start, end, _), action in zip(parts, row["casing"]):
        if action and action != "keep":
            edits.append((start, end, CASE[action](text[start:end])))
    for first, stop, target in row["sound"]:
        a, b = parts[first][0], parts[stop-1][1]
        if (text[a:b] != " ".join(w for _, _, w in parts[first:stop])
                or target not in table.get(text[a:b], ())
                or any(row["casing"][first:stop])):
            raise ValueError("Unrecoverable sound-alike")
        edits.append((a, b, target))
    limit = len(text)
    for start, end, replacement in sorted(edits, reverse=True):
        if end > limit:
            raise ValueError("Conflicting gold labels")
        text = text[:start] + replacement + text[end:]
        limit = start
    return text
