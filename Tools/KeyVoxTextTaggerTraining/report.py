"""Count post-processor outcomes, including misses, without scoring any held-out data."""
from collections import Counter, defaultdict
import json

from rapidfuzz.distance import Levenshtein

from dev import RUN, captures, key, underlying, words
from judgments import Audit, indirect_cases
from operating_point import safe
from labels import CASE
from tune import identity, selected
from dataset import save


def category(fix, heard, intended):
    if fix == "sound":
        return ["sound", f"{heard}->{intended}"]
    return [fix]


def verify_edits(rows, replay):
    limits = json.loads((RUN/"thresholds.json").read_text())
    predictions = json.loads((RUN/"proposals.json").read_text())
    if list(map(key, predictions)) != list(map(key, rows)):
        raise ValueError("Mismatched reference captures")
    for row in predictions:
        original = words(row["inlineText"])
        expected = [e for e in selected(row["w8"], limits)
                    if e[0] != "casing" or CASE[e[3]](original[e[1]]) != original[e[1]]]
        actual = sorted(identity(e) for e in replay[key(row)]["edits"])
        if expected != actual:
            raise ValueError(f"Swift and W8A32 disagree on {key(row)}")


def summarize(rows, results):
    scores = defaultdict(lambda: defaultdict(Counter))
    clips = defaultdict(lambda: defaultdict(set))
    metrics = defaultdict(Counter)
    audit = Audit()
    for row in rows:
        provider, uid = key(row)
        result = results.pop(key(row))
        if row["processedText"] != result["before"]:
            raise ValueError(f"Post-processing drift on {uid} {provider}")
        counts = metrics[provider]
        counts["utterances"] += 1
        for name, split in (("word", str.split), ("character", list)):
            target = split(row["gold"])
            counts[name+"_total"] += len(target)
            for side in ("before", "after"):
                counts[name+"_"+side] += Levenshtein.distance(split(result[side]), target)

        def count(groups, metric):
            for group in groups:
                scores[provider][group][metric] += 1
                clips[provider][group, metric].add(uid)

        for error in row["errors"]:
            count(category(error["fix"], error.get("heard_count"), error.get("intended_count")), "errors")
        credited_cases = set()
        for index, edit in enumerate(result["edits"]):
            error = underlying(row, edit)
            groups = category(edit["fix"], edit["stop"]-edit["index"],
                              error["intended_count"] if error and edit["fix"] == "sound"
                              else len(words(edit["value"])))
            if not any(e["fix"] == edit["fix"] for e in row["errors"]):
                count(groups, "clean_edits")
            verdict = audit.classify(row, result, index)
            if verdict:
                count(groups, verdict)
            if verdict == "full" and edit["fix"] == "casing":
                credited_cases.add(error["index"])

        for _ in indirect_cases(row, result, credited_cases):
            count(["casing"], "full")
            count(["casing"], "via_boundary")
    if results:
        raise ValueError("Extra replay results")
    audit.require_votes()
    for provider, groups in scores.items():
        for group, counts in groups.items():
            for metric in list(counts):
                counts[metric+"_clips"] = len(clips[provider][group, metric])
    return dict(scores=scores, metrics=metrics)


if __name__ == "__main__":
    rows = captures()
    results = json.loads((RUN/"replay.json").read_text())
    if len(rows) != len(results):
        raise ValueError("Incomplete replay")
    replay = {key(row): row for row in results}
    verify_edits(rows, replay)
    report = summarize(rows, replay)
    for provider, groups in report["scores"].items():
        for fix in ("boundary", "casing", "sound"):
            if not safe(groups[fix]["full"], groups[fix]["harmful"]):
                raise ValueError(f"{provider} {fix} exceeds the dev harm limit")
    save(RUN/"report.json", report)
    print(report)
