"""The sentence periods and the capitals the runtime judges, mirrored from its word tokenizer."""
import re

from labels import TERMINALS, before
from piece_scores import SP_DIFF_LIMIT, frequent, sp_diff

CLAUSE_BREAKS = frozenset('.?!…,:;()[]"“”')
VOWELS = frozenset("aeiouy")


def sentence_period(text, parts, i):
    """Whether the mark before a word is a period that ends a sentence, not one that closes an initial or a
    title written without vowels."""
    previous = parts[i-1][2]
    return (before(text, parts, i).strip() == "." and len(previous) > 1
            and not (previous == previous.capitalize() and not VOWELS & set(previous.lower())
                     and previous.isalpha()))


def stray_candidates(text, parts, processor):
    """Common words that carry a capital first letter and no other, stand inside a sentence or after a comma, and
    are not part of a title, proper-noun run, hyphenated compound, or numbered label. Only the most frequent
    words may follow a capitalized one."""
    n = len(parts)

    def gap(i):
        return before(text, parts, i)

    def base_len(word):
        return len(re.split("['’]", word)[0])

    def has_clause_break(string):
        return any(ch in CLAUSE_BREAKS for ch in string)

    def is_title_word(i):
        if not (0 <= i < n):
            return False
        word = parts[i][2]
        return base_len(word) > 1 and word[0].isupper() and word == word.capitalize()

    def is_sentence_start(i):
        if i == 0:
            return True
        stripped = gap(i).strip()
        return bool(stripped) and stripped[-1] in TERMINALS

    def common(word):
        if len(processor.encode(word.lower())) != 1:
            return False
        return frequent(word, processor) or sp_diff(word, processor) >= SP_DIFF_LIMIT

    candidates = []
    for i in range(1, n):
        after_comma = gap(i).strip() == ","
        if not after_comma and (not gap(i) or not gap(i).isspace()):
            continue
        word = parts[i][2]
        if (not word.replace("'", "").replace("’", "").isalpha()
                or not word[0].isupper() or word != word.capitalize() or base_len(word) <= 1):
            continue
        next_gap = gap(i + 1) if i + 1 < n else text[parts[i][1]:]
        if next_gap.startswith("-"):
            continue
        if next_gap and next_gap.isspace() and i + 1 < n and parts[i + 1][2][0].isdigit():
            continue
        prev_word = parts[i - 1][2]
        if not after_comma and not prev_word.islower() and not frequent(word, processor):
            if not (is_sentence_start(i - 1) and prev_word[0].isupper()
                    and prev_word == prev_word.capitalize()
                    and frequent(prev_word, processor)):
                continue
        if i + 1 < n and not has_clause_break(next_gap) and parts[i + 1][2][0].isupper():
            continue
        bridged = False
        for back in (2, 3):
            j = i - back
            if j > 0 and all(not has_clause_break(gap(k)) for k in range(j + 1, i + 1)):
                between = [parts[k][2] for k in range(j + 1, i)]
                if all(bw.islower() and len(bw) <= 4 for bw in between) and not is_sentence_start(j) and is_title_word(j):
                    bridged = True
                    break
        if not bridged:
            for fwd in (2, 3):
                j = i + fwd
                if j < n and all(not has_clause_break(gap(k)) for k in range(i + 1, j + 1)):
                    between = [parts[k][2] for k in range(i + 1, j)]
                    if all(bw.islower() and len(bw) <= 4 for bw in between) and is_title_word(j):
                        bridged = True
                        break
        if bridged or not common(word):
            continue
        candidates.append(i)
    return candidates
