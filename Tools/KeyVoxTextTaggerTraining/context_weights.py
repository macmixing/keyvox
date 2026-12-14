"""Reweight eligible sites by smoothed ratios of dev to synthetic feature shares."""
from collections import Counter
import json
import math

from dataset import DATA, LOCAL, digest, save
from contexts import case_features, depth, sound_features, split_features
from corpus_counts import COUNTS, load
from labels import CASE, GAP

PROFILE = DATA/"contexts.json"


def estimate(observed, reference):
    bins = set(observed) | set(reference)
    def probability(values, name):
        return (values.get(name, 0)+1)/(sum(values.values())+len(bins))
    return {k: round(math.log(probability(observed,k)/probability(reference,k)), 6) for k in bins}


def fit():
    reference = json.loads((LOCAL/"before-contexts.json").read_text())["synthetic"]
    real = json.loads((LOCAL/"dev-contexts.json").read_text())
    weights = {}
    for name in (*CASE, *GAP, "available"):
        weights[name] = {}
        for feature, counts in reference[name].items():
            if feature in ("after_split", "seam", "first", "initial", "available"):
                continue
            observed = sum((Counter(real[p].get(name, {}).get(feature, {}))
                            for p in ("whisper", "parakeet")), Counter())
            if sum(observed.values()) >= 10:
                weights[name][feature] = estimate(observed, counts)
    save(PROFILE, dict(counts_sha256=digest(COUNTS), log_ratios=weights))


class ContextWeights:
    def __init__(self):
        data = json.loads(PROFILE.read_text())
        if digest(COUNTS) != data["counts_sha256"]:
            raise ValueError("Clean word statistics mismatch")
        self.ratios = data["log_ratios"]
        self.stats = load()

    def weight(self, name, features):
        # Correlated features share evidence. Temper the product and bound
        # the influence of sparsely observed bins in both directions.
        terms = [values.get(str(features[k]), 0.) for k, values in self.ratios[name].items()]
        return math.exp(max(-5., min(5., sum(terms)*0.7)))

    def split(self, action, text, parts, i):
        return self.weight(action, split_features(self.stats, parts, i, *depth(text, parts, i)))

    def case(self, action, parts, i):
        return self.weight(action, case_features(self.stats, parts, i))

    def sound(self, counts, heard, target):
        return self.weight("available", sound_features(counts, heard, target))


if __name__ == "__main__":
    fit()
