"""Label the sentence marks of a transcript from its human reference, misheard words included."""
import re

from alignment import anchors, gaps, words

# A period is not a false one where the reference ends a sentence, or parts two clauses with a semicolon,
# colon, dash, bracket or quote. Without it those clauses would run together.
CLAUSE_ENDS = re.compile(r"[.?!…;:–—()\[\]\"“”«»„]|\s[-'‘]|[-]\s")


def ends_clause(gap):
    return bool(CLAUSE_ENDS.search(gap))


# Past this many words without a match, the reference does not cover what was said there.
LONGEST_MISMATCH = 6


def drops_a_mark(gap, word, opens_sentence):
    """Whether the reference starts a sentence here without writing the mark that ends the one before."""
    return (opens_sentence is not None and gap.isspace() and len(word) > 1 and word == word.capitalize()
            and opens_sentence(word))


def mark_actions(text, reference, indices, opens_sentence=None):
    """The right action for the mark before each given word, None where the reference cannot tell.

    Where the engine misheard the words around a mark, any clause end in that stretch keeps the mark, since
    its place there is unknown. `opens_sentence` tells the words that only carry a capital to open one."""
    heard, ref, ref_gaps = words(text), words(reference), gaps(reference)
    pairs = [(-1, -1), *anchors(heard, ref), (len(heard), len(ref))]
    actions = {}
    for index in indices:
        left = max(pair for pair in pairs if pair[0] < index)
        right = min(pair for pair in pairs if pair[0] >= index)
        if max(right[0] - left[0], right[1] - left[1]) - 1 > LONGEST_MISMATCH:
            actions[index] = None
            continue
        places = range(max(left[1] + 1, 1), min(right[1], len(ref) - 1) + 1)
        if any(ends_clause(ref_gaps[j]) or drops_a_mark(ref_gaps[j], ref[j], opens_sentence) for j in places):
            actions[index] = "keep"
        else:
            actions[index] = "replace_with_comma" if any("," in ref_gaps[j] for j in places) else "remove"
    return actions
