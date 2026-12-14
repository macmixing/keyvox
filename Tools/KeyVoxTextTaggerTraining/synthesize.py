"""Place a requested combination of edits on one clean window or decline it."""
from labels import CASE, GAP, SEAM, before, eligible, labels
from phrases import spans


def casing_options(text, parts, used):
    for i, (_, _, word) in enumerate(parts):
        if i in used or not eligible(text, parts, i) or not i:
            continue
        gap = before(text, parts, i)
        if gap not in (" ", ", ", "; ", ": "):
            continue
        if word.islower():
            yield i, "lowercase", word.capitalize()
        elif len(word) > 1:
            yield i, "all_caps" if word.isupper() else "capitalized", word.lower()


def pause_sites(text, parts, used):
    # At least two words on each side of an unpunctuated pause.
    for i in range(1, len(parts)):
        if i in used or not eligible(text, parts, i) or not parts[i][2][0].isalpha():
            continue
        gap = before(text, parts, i)
        if gap == GAP["replace_with_comma"]:
            action = "replace_with_comma"
        elif (gap == GAP["remove"] and i >= 2 and i + 1 < len(parts)
              and before(text, parts, i-1) == before(text, parts, i+1) == " "):
            action = "remove"
        else:
            continue
        yield i, action, parts[i][2].islower()


def pauses(text, parts, action, paired, used):
    # Rank unpunctuated gaps by available context on both sides in this clause.
    # A real comma is itself evidence of a pause.
    for i, repair, lowercase in pause_sites(text, parts, used):
        if (action, paired is not False) != (repair, lowercase):
            continue
        if action == "remove":
            left, right = i - 1, i
            while left and before(text, parts, left) == " ":
                left -= 1
            while right + 1 < len(parts) and before(text, parts, right+1) == " ":
                right += 1
            depth = min(i - left, right - i + 1)
            yield i, depth
        else:
            yield i, 1


class Generator:
    def __init__(self, lexicon, rng, context=None):
        self.context = context
        self.lexicon = lexicon
        self.rng = rng

    def sample(self, text, budget, *, prefer_context=False):
        parts = list(spans(text, self.lexicon))
        used, gaps, cases = set(), {}, {}
        for action, location, mark, paired in sorted(budget.boundaries, key=lambda b: b[3] is not False):
            options = list(pauses(text, parts, action, paired, used))
            if not options:
                return
            indices, weights = zip(*options)
            if self.context:
                weights = [self.context.split(action, text, parts, i) for i in indices]
            i = self.rng.choices(indices, weights)[0]
            used.add(i)
            gaps[i] = action, mark + (SEAM if location == "seam" else " ")
            if paired:
                cases[i] = "lowercase", parts[i][2].capitalize()
        for action in budget.cases:
            options = [(i, replacement) for i, label, replacement in casing_options(text, parts, used)
                       if label == action]
            if not options:
                return
            if self.context:
                weights = [self.context.case(action, parts, i) for i, _ in options]
                if prefer_context and self.rng.random() > max(weights):
                    return
                i, replacement = self.rng.choices(options, weights)[0]
            else:
                i, replacement = self.rng.choice(options)
            cases[i] = action, replacement
            used.add(i)
        return self.render(text, parts, gaps, cases)

    def render(self, text, parts, gaps, cases):
        result, boundaries, casing = [], {}, {}
        for i, (start, end, _) in enumerate(parts):
            if i in gaps:
                boundaries[i], gap = gaps[i]
                result.append(gap)
            else:
                result.append(before(text, parts, i))
            word = text[start:end]
            if i in cases:
                action, replacement = cases[i]
                # Casing must preserve the original spelling, including apostrophes.
                if word != parts[i][2] or replacement == word or CASE[action](replacement) != word:
                    return
                casing[i] = action
                word = replacement
            result.append(word)
        result.append(text[parts[-1][1]:])
        corrupted = "".join(result)
        final = list(spans(corrupted, self.lexicon))
        if len(final) != len(parts):
            return
        if SEAM in corrupted:
            inline = list(spans(corrupted.replace(SEAM, " "), self.lexicon))
            # Pairing quotes across a seam can absorb or release apostrophes.
            # Reject a draw if the two hosts would see different heard keys.
            if [w for _, _, w in inline] != [w for _, _, w in final]:
                return
        return labels(corrupted, final, boundaries, casing)
