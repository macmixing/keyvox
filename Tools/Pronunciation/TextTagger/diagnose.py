"""Analyze fitting errors by default. Explicit final run also audits the older eligibility gate."""
import argparse
from collections import Counter
import json
from pathlib import Path

from artifacts import check_build, report_path
from audit import classify, readings
from budget import SEARCH_FLOOR, upper_bound
from evaluation import coverage, direction, split
from groups import LIMIT, evidence
from phones import lookup, streams, supported
from phrases import spans
from pins import WORK, OUTPUT
from pronunciations import load, usable
from rules import fitting_rules, shape


def surfaces(row):
    return tuple(" ".join(row[k]).replace("’", "'") for k in ("heard", "intended"))


def occurrences(path, rows, lexicon):
    """Recover sub-floor frequencies without retaining a full singleton inventory."""
    goals = {s for row in rows for s in surfaces(row)}
    widths = {}
    for goal in goals:
        widths.setdefault(goal.split()[0], set()).add(len(goal.split()))
    counts = Counter()
    with path.open() as documents:
        for line in documents:
            text = json.loads(line)["text"]
            matches = list(spans(text, lexicon))
            for i, (_, _, word) in enumerate(matches):
                for n in widths.get(word, ()):
                    if i + n > len(matches):
                        continue
                    seq = " ".join(m[2] for m in matches[i:i+n])
                    if seq in goals and all(text[matches[j][1]:matches[j+1][0]].isspace()
                                            for j in range(i, i + n - 1)):
                        counts[seq] += 1
    return counts


def unavailable(pair, lexicon, generated, counts, frequencies):
    missing = [s for s in pair if s not in counts]
    if not missing:
        return None
    if any(" " in s and not frequencies[s] for s in missing):
        return "unobserved phrase"
    if any(not frequencies[s] for s in missing):
        return "unobserved word"
    if any(lookup(w, lexicon) not in lexicon for s in missing for w in s.split()):
        return "missing pronunciation"
    if any(not supported(s.split(), generated, lexicon) for s in missing):
        return "unsupported initialism"
    return "below floor"


def diagnose(panel, baseline=None):
    table_hash = check_build()
    destination = report_path(table_hash, baseline is not None)
    if baseline:
        for name in ("lexicon.tsv", "supplement.tsv", "oov.txt", "counts.json", "windows.jsonl"):
            if not (baseline / name).is_file():
                raise FileNotFoundError(baseline / name)
    with destination.open("x" if baseline else "w") as output:
        measure(panel, baseline, table_hash, output)


def measure(panel, baseline, table_hash, output):
    fit, held = split(panel)
    rows = held if baseline else fit
    lexicon, generated = load()
    rules = fitting_rules(fit)
    counts = json.loads((WORK / "counts.json").read_text())
    path = OUTPUT / "sound-alike-groups-en.tsv"
    with path.open() as file:
        table = {head: targets for head, *targets in (line.rstrip().split("\t") for line in file)}
    with (WORK / "ranked.tsv").open() as file:
        ranked = {head: targets for head, *targets in (line.rstrip().split("\t") for line in file)}
    audit = readings(rows)
    frequencies = occurrences(WORK / "windows.jsonl", rows, lexicon)
    details = []
    for row in rows:
        h, t = surfaces(row)
        left, right = h.split(), t.split()
        reason = unavailable((h, t), lexicon, generated, counts, frequencies)
        if t in table.get(h, ()):
            reason = "hit"
        elif reason is None and not all(usable(s, lexicon, generated) for s in (h, t)):
            reason = "unsupported surface"
        elif t in ranked.get(h, ()):
            reason = "mapped size"
        elif reason is None:
            rank = evidence(streams(left, lexicon), streams(right, lexicon),
                            shape(left), shape(right), rules)
            if rank is None:
                reason = "outside learned rules"
            elif upper_bound(h, t, counts) < SEARCH_FLOOR:
                reason = "mapped size"
            elif len(ranked.get(h, ())) == LIMIT:
                reason = "cap"
            else:
                raise ValueError("Admissible candidate lost before ranking")
        details.append(dict(id=row["id"], provider=row["provider"], index=row["index"],
                            direction=direction(row), cause=reason,
                            audit=classify(streams(left, audit), streams(right, audit))))
    if baseline:
        old_lexicon, old_generated = load(baseline)
        old_counts = json.loads((baseline / "counts.json").read_text())
        old_freq = occurrences(baseline / "windows.jsonl", rows, old_lexicon)
        for row, result in zip(rows, details):
            pair = surfaces(row)
            result["previous_gate"] = unavailable(pair, old_lexicon, old_generated, old_counts, old_freq)
            result["previous_missing_reading"] = any(
                lookup(w, old_lexicon) not in old_lexicon for s in pair for w in s.split())
            result["previous_observed"] = all(old_freq[s] for s in pair)
            result["previous_eligible"] = [s in old_counts for s in pair]
        print("Old gate", Counter(r["previous_gate"] for r in details))
    if check_build() != table_hash:
        raise ValueError("Table changed during diagnosis")
    report = dict(sha256=table_hash, coverage=coverage(rows, table), errors=details)
    json.dump(report, output, indent=2)
    print(report["coverage"])
    for k in ("cause", "audit"):
        print(k, Counter(r[k] for r in details))


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("panel", type=Path)
    parser.add_argument("--final-with-baseline", type=Path)
    args = parser.parse_args()
    diagnose(args.panel, args.final_with_baseline)
