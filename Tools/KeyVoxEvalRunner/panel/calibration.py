"""Estimate per-fix frequencies on the random dev sample, including zero-error clips."""
from collections import Counter, defaultdict
from math import sqrt

from alignment import words
from panel import PROVIDERS


def estimate(groups, scale):
    """Ratio and approximate 95% margin, holding each source's denominator share fixed."""
    numerator = denominator = variance = 0
    for clusters in groups.values():
        hits, size = map(sum, zip(*clusters.values()))
        numerator += hits
        denominator += size
        n = len(clusters)
        if n < 2:
            raise ValueError("Need two independent groups per source for uncertainty")
        residuals = (x - hits / size * y for x, y in clusters.values())
        variance += n / (n - 1) * sum(r * r for r in residuals)
    return {"count": numerator, "rate": scale * numerator / denominator,
            "margin95": 1.96 * scale * sqrt(variance) / denominator}


def rates(clips, errors):
    sample = {uid: clip for uid, clip in clips.items() if clip["selection"] == "random"}
    if not sample:
        raise ValueError("Missing random dev sample")
    sizes = {uid: len(words(clip["gold_text"])) for uid, clip in sample.items()}
    counts = Counter((e["provider"], e["fix"], e["id"]) for e in errors if e["id"] in sample)
    providers = {}
    for provider in PROVIDERS:
        providers[provider] = {}
        for fix in ("boundary", "casing", "sound"):
            events = defaultdict(lambda: defaultdict(lambda: [0, 0]))
            affected = defaultdict(lambda: defaultdict(lambda: [0, 0]))
            for uid, clip in sample.items():
                # Anonymous FLEURS readers have no published speaker key.
                group = uid if clip["speaker"] is None else clip["speaker"]
                n = counts[provider, fix, uid]
                for table, hits, size in ((events, n, sizes[uid]), (affected, n > 0, 1)):
                    row = table[clip["source"]][group]
                    row[0] += hits
                    row[1] += size
            providers[provider][fix] = {
                "per_1000_words": estimate(events, 1000),
                "affected_percent": estimate(affected, 100),
            }
    return {"utterances": len(sample), "words": sum(sizes.values()), "providers": providers}
