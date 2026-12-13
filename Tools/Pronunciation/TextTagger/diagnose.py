"""Analyze fitting errors by default. Only --final measures reserved coverage."""
import argparse
from collections import Counter
import json
from pathlib import Path

from artifacts import check_build, report_path
from audit import classify, readings
from table import LIMIT, read
from evaluation import coverage, direction, split
from groups import evidence
from phones import lookup, streams, supported
from phrases import FLOOR, spans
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


def unavailable(pair, lexicon, generated, frequencies):
    if any(" " in s and not frequencies[s] for s in pair):
        return "unobserved phrase"
    if any(not frequencies[s] for s in pair):
        return "unobserved word"
    if any(lookup(w, lexicon) not in lexicon for s in pair for w in s.split()):
        return "missing pronunciation"
    if any(not supported(s.split(), generated, lexicon) for s in pair):
        return "unsupported initialism"
    if any(frequencies[s] < FLOOR for s in pair):
        return "below floor"
    return None


def diagnose(panel, final=False):
    table_hash = check_build()
    destination = report_path(table_hash, final)
    fit, held = split(panel)
    with destination.open("x" if final else "w") as output:
        measure(fit, held if final else fit, table_hash, output)


def measure(fit, rows, table_hash, output):
    lexicon, generated = load()
    rules = fitting_rules(fit)
    table = read(OUTPUT / "sound-alike-groups-en.tsv")
    audit = readings(rows)
    frequencies = occurrences(WORK / "windows.jsonl", rows, lexicon)
    details = []
    for row in rows:
        h, t = surfaces(row)
        left, right = h.split(), t.split()
        reason = unavailable((h, t), lexicon, generated, frequencies)
        if t in table.get(h, ()):
            reason = "hit"
        elif reason is None and not all(usable(s, lexicon, generated) for s in (h, t)):
            reason = "unsupported surface"
        elif reason is None:
            rank = evidence(streams(left, lexicon), streams(right, lexicon),
                            shape(left), shape(right), rules)
            if rank is None:
                reason = "outside learned rules"
            elif len(table.get(h, ())) == LIMIT:
                reason = "cap"
            else:
                raise ValueError("Admissible candidate lost before ranking")
        details.append(dict(id=row["id"], provider=row["provider"], index=row["index"],
                            direction=direction(row), cause=reason,
                            audit=classify(streams(left, audit), streams(right, audit))))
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
    parser.add_argument("--final", action="store_true")
    args = parser.parse_args()
    diagnose(args.panel, args.final)
