"""Place a requested combination of edits on one clean window or decline it."""
from functools import lru_cache
from itertools import accumulate

from candidates import Index, invert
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
        if (action, paired) != (repair, lowercase):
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


def sound_sites(index, text, parts):
    for i, j, target in index.matches(text, parts):
        if (text[parts[i][0]:parts[j-1][1]] == target
                and all(eligible(text, parts, k) for k in range(i, j))):
            yield i, j, target


class Generator:
    def __init__(self, table, lexicon, counts, rng):
        self.heard = Index(table)
        self.intended = Index(invert(table))
        self.lexicon = lexicon
        self.counts = counts
        self.rng = rng

    @lru_cache(maxsize=32768)
    def alternatives(self, target, length):
        forms = [h for h in self.intended.sequences[target] if h.count(" ") + 1 == length]
        return forms, list(accumulate(self.counts[h] for h in forms))

    def sound_options(self, text, parts, wanted):
        for i, j, target in sound_sites(self.intended, text, parts):
            for pair in wanted:
                if pair[1] == j-i:
                    forms, weights = self.alternatives(target, pair[0])
                    if forms:
                        yield pair, (i, j, forms, weights, target)

    def sample(self, text, budget):
        parts = list(spans(text, self.lexicon))
        used, changes, gaps, cases = set(), {}, {}, {}
        if budget.sounds:
            options = {pair: [] for pair in budget.sounds}
            for pair, choice in self.sound_options(text, parts, options):
                options[pair].append(choice)
            for pair in sorted(budget.sounds, key=lambda p: len(options[p])):
                choices = [v for v in options[pair] if used.isdisjoint(range(v[0], v[1]))]
                if not choices:
                    return
                # Sampling a site by its total mass, then a form within that
                # site, gives each (site, form) its corpus-frequency weight.
                i, j, forms, weights, target = self.rng.choices(choices, [v[3][-1] for v in choices])[0]
                heard = self.rng.choices(forms, cum_weights=weights)[0]
                used.update(range(i, j))
                changes[i] = j, heard, target
        for action, location, mark, paired in sorted(budget.boundaries, key=lambda b: b[3]):
            options = list(pauses(text, parts, action, paired, used))
            if not options:
                return
            indices, weights = zip(*options)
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
            i, replacement = self.rng.choice(options)
            cases[i] = action, replacement
            used.add(i)
        return self.render(text, parts, changes, gaps, cases)

    def render(self, text, parts, changes, gaps, cases):
        result, boundaries, casing, sound = [], {}, {}, []
        i = position = 0
        while i < len(parts):
            start, end, _ = parts[i]
            if i in gaps:
                boundaries[position], gap = gaps[i]
                result.append(gap)
            else:
                result.append(before(text, parts, i))
            if i in changes:
                i, heard, target = changes[i]
                stop = position + len(heard.split())
                sound.append([position, stop, target])
                result.append(heard)
                position = stop
                continue
            word = text[start:end]
            if i in cases:
                action, replacement = cases[i]
                # Casing must preserve the original spelling, including apostrophes.
                if word != parts[i][2] or replacement == word or CASE[action](replacement) != word:
                    return
                casing[position] = action
                word = replacement
            result.append(word)
            position += 1
            i += 1
        result.append(text[parts[-1][1]:])
        corrupted = "".join(result)
        final = list(spans(corrupted, self.lexicon))
        if (len(final) != position or any(not eligible(corrupted, final, k)
                                         for a, b, _ in sound for k in range(a, b))):
            return
        return labels(corrupted, final, self.heard, boundaries, casing, sound)
