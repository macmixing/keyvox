"""Compare aggregate dev, teacher and replayed synthetic contexts. Never export words."""
import argparse
from collections import Counter, defaultdict
from pathlib import Path
import json

from dataset import DATA, LOCAL, save
from candidates import load
from alignment import anchors, gaps, words
from contexts import window, case_features, split_features, sound_features, depth
from corpus_counts import load as load_counts
from labels import before, TERMINALS
from phrases import spans
from shards import read


def profile(teacher=None, manifest=DATA/"shards.json"):
    stats, counts = load_counts(), json.loads((LOCAL/"inventory.json").read_text())["counts"]
    table, edges = load()
    result = defaultdict(lambda: defaultdict(lambda: defaultdict(Counter)))

    def record(group, name, features):
        for k, value in features.items():
            result[group][name][k][value] += 1

    def collect(text, observations, group):
        parts = list(spans(text, edges))
        record(group, "window", window(text, parts))
        for fix, index, stop, value, seam, state in observations:
            groups = [] if state and state.endswith(("_unverified", "_conflict")) else [group]
            if state:
                groups.append(state)
            if fix == "boundary":
                features = split_features(stats, parts, index, *depth(text, parts, index))
                features["seam"] = int(seam)
                name = value
            elif fix == "casing":
                features = case_features(stats, parts, index)
                features["after_split"] = int(before(text, parts, index).strip() in TERMINALS)
                name = value
            else:
                heard = " ".join(w for _, _, w in parts[index:stop])
                features = sound_features(counts, heard, value)
                features["available"] = int(value in table.get(heard, ()))
                features["initial"] = int(not index or before(text, parts, index).strip() in TERMINALS)
                name = "sound"
            for label in groups:
                record(label, name, features)
                record(label, fix+"_window", window(text, parts))
                if fix == "sound" and features["available"]:
                    record(label, "available", features)

    if teacher:
        from dev import captures, correct, key, underlying
        from curves import candidates
        rows = json.loads(teacher.read_text())
        assert list(map(key, captures())) == list(map(key, rows))
        for row in rows:
            original = words(row["inlineText"])
            indices = dict(anchors(words(row["processedText"]), original))
            observations, credited = [], set()
            gold = words(row["gold"])
            reference = dict(anchors(original, gold))
            separators = gaps(row["gold"])
            raw_gaps = gaps(row["inlineText"])
            paragraph_gaps = gaps(row["paragraphsText"])
            for edit in candidates(row, row["teacher"]):
                error = underlying(row, edit)
                if correct(row, edit, error):
                    credited.add((error["fix"], error["index"]))
                else:
                    a, b = edit["index"], edit["stop"]
                    j = reference.get(a)
                    same = (j is not None and original[a:b] == gold[j:j+b-a]
                            and all(reference.get(k) == j+k-a for k in range(a, b)))
                    if edit["fix"] == "boundary":
                        same = j is not None and raw_gaps[a].strip() == separators[j].strip()
                    state = "_conflict" if same else "_unverified"
                    observations.append((edit["fix"], a, b, edit["value"],
                                         "\n\n" in paragraph_gaps[a], row["provider"]+state))
            for e in row["errors"]:
                i = indices[e["index"]]
                value = e.get("action") or " ".join(e["intended"]).replace("’", "'")
                if e["fix"] == "casing" and original[i] == e["intended"]:
                    # This is a processed-output error only, not a raw corruption.
                    continue
                state = "hit" if (e["fix"], e["index"]) in credited else "miss"
                observations.append((e["fix"], i, i+e.get("heard_count",1), value,
                                     e.get("location")=="seam", row["provider"]+"_"+state))
            collect(row["inlineText"], observations, row["provider"])
    else:
        data = json.loads(manifest.read_text())
        for shard in data["base"]:
            for n, row in enumerate(read(shard)):
                if n % 50:
                    continue
                labels = [("boundary", i, i+1, v, i in row["seams"], None) for i,v in row["boundary"] if v != "keep"]
                labels += [("casing", i, i+1, v, False, None) for i,v in enumerate(row["casing"]) if v and v!="keep"]
                labels += [("sound", a, b, t, False, None) for a,b,t in row["sound"]]
                collect(row["text"], labels, "synthetic")
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group()
    source.add_argument("--teacher", type=Path)
    source.add_argument("--manifest", type=Path, default=DATA/"shards.json")
    parser.add_argument("output")
    args = parser.parse_args()
    save(LOCAL/args.output, profile(args.teacher, args.manifest))
