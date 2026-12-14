"""Nonlexical context features shared by error profiling and corruption sampling."""
from bisect import bisect_right

from inputs import key
from labels import before, GAP, TERMINALS


def frequency(n):
    return bisect_right((10, 100, 1000, 10000, 100000), n)


def window(text, parts):
    words = [word for _, _, word in parts]
    length = len(words)
    comma = GAP["replace_with_comma"].strip()
    return dict(length=bisect_right((10, 20, 40, 80), length),
                number=int(any(c.isdigit() for c in text)),
                apostrophe=int(any("'" in w for w in words)),
                comma=min(text.count(comma), 2),
                endings=min(sum(c in TERMINALS for c in text), 3),
                short=int(sum(len(w) <= 3 for w in words) >= length/2),
                capitals=min(sum(w[0].isupper() for w in words[1:]), 3))


def word_features(stats, word):
    n, mid, caps, _, _, _ = stats.get(key(word), (0,)*6)
    return dict(frequency=frequency(n), usual_case=bisect_right((.02, .25, .75, .98), (caps+1)/(mid+2)),
                width=bisect_right((3, 5, 8), len(word)))


def split_features(stats, parts, i, left, right):
    a = stats.get(key(parts[i-1][2]), (0,)*6)
    b = stats.get(key(parts[i][2]), (0,)*6)
    return dict(word_features(stats, parts[i][2]),
                left=bisect_right((3, 6, 12), left), right=bisect_right((3, 6, 12), right),
                pause=bisect_right((.02, .05, .1, .25), (b[3]+1)/(b[0]+20)+(a[4]+1)/(a[0]+20)),
                starts=bisect_right((.02, .05, .2), (b[5]+1)/(b[0]+20)),
                preceding=frequency(a[0]))


def case_features(stats, parts, i):
    return dict(word_features(stats, parts[i][2]),
                adjacent=int(any(parts[j][2][0].isupper() for j in (i-1, i+1) if 0 <= j < len(parts))),
                first=int(i == 0))


def sound_features(counts, heard, target):
    h, t = counts.get(heard, 0), counts.get(target, 0)
    return dict(heard=frequency(h), target=frequency(t), same_case=int(heard[0].isupper()==target[0].isupper()),
                ratio=bisect_right((.01, .1, 1., 10., 100.), (h+1)/(t+1)),
                width=bisect_right((3, 5, 8), len(heard.replace(" ", ""))),
                contraction=int("'" in heard or "'" in target),
                same_initial=int(key(heard[0]) == key(target[0])))


def depth(text, parts, i):
    a = i-1
    while a and not before(text, parts, a).strip():
        a -= 1
    b = i+1
    while b < len(parts) and not before(text, parts, b).strip():
        b += 1
    return i-a, b-i
