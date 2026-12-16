"""How common a word is by the tokenizer's own scores, as the runtime reads them."""
COMMON_PIECES = 500
SP_DIFF_LIMIT = 4.0


def frequent(word, processor):
    """Whether the word in lowercase is one of the most frequent pieces."""
    pieces = processor.encode(word.lower())
    return len(pieces) == 1 and pieces[0] < COMMON_PIECES


def sp_diff(word, processor):
    """How much more likely the tokenizer finds the word without its capital."""
    lo = processor.encode(word.lower())
    hi = processor.encode(word)
    return sum(processor.get_score(i) for i in lo) - sum(processor.get_score(i) for i in hi)
