"""Label capitals inside a sentence from the human reference, misheard words included."""
from alignment import anchors, gaps, words
from mark_labels import ends_clause


def stray_capitals(text, reference, indices):
    """For each given word, whether its capital is stray and whether the reference has the same word.

    A misheard capital is stray only when every reference word in its place is lowercase. A word the
    reference lacks has no place of its own, so its capital is stray when no clause ends there."""
    heard, ref, ref_gaps = words(text), words(reference), gaps(reference)
    matched = dict(anchors(heard, ref))
    pairs = [(-1, -1), *matched.items(), (len(heard), len(ref))]
    result = {}
    for index in indices:
        if index in matched:
            start, stop = matched[index], matched[index] + 1
        else:
            start = max(j for i, j in pairs if i < index) + 1
            stop = min(j for i, j in pairs if i > index)
        if start < stop:
            stray = all(word[0].islower() for word in ref[start:stop])
        else:
            stray = 0 < start < len(ref) and not ends_clause(ref_gaps[start])
        result[index] = stray, index in matched
    return result
