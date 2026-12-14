"""Inclusive SentencePiece endpoints shared by student training and reference inference."""
from bisect import bisect_left, bisect_right


def piece_ranges(processor, pieces, words):
    starts = [p.begin for p in pieces]
    ends = [p.end for p in pieces]
    for a, b, _ in words:
        first = bisect_right(ends, a)
        # SentencePiece assigns the source width to the final fallback byte.
        # Only earlier bytes of that scalar can extend the range to the left.
        while first and starts[first-1] == a and processor.is_byte(pieces[first-1].id):
            first -= 1
        yield first, bisect_left(starts, b)-1
