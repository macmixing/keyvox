"""English dev operating points, before downstream processing, for model selection."""
import argparse
from collections import Counter, defaultdict
import json

import sentencepiece
import torch

from dev import RUN, captures, correct, underlying, words
from examples import LOCAL, TABLE, read_table
from dataset import save
from index_table import vocabulary
from labels import CASE
from reference import checkpoint
from tune import proposals, selected

FIXES = ("boundary", "casing", "sound")
GRID = (0., .4, .5, .6, .7, .75, .8, .85, .9, .925, .95, .975, .99, .995, .999)


def candidates(row, predicted):
    # Score each head on its own to isolate ranking from cross-head suppression.
    heard = words(row["inlineText"])
    spans = [e for e in predicted if e["fix"] == "sound"]
    winners = set(selected(spans, {"sound_alike": 0.}))
    for edit in predicted:
        value, index = edit["value"], edit["index"]
        if edit["fix"] == "sound" and ("sound", index, edit["stop"], value) not in winners:
            continue
        if edit["fix"] == "casing" and CASE[value](heard[index]) == heard[index]:
            continue
        yield edit


def curve(rows, model):
    errors = Counter()
    points = defaultdict(list)
    for row in rows:
        for error in row["errors"]:
            errors[row["provider"], error["fix"]] += 1
        for edit in candidates(row, row[model]):
            ok = correct(row, edit, underlying(row, edit))
            points[row["provider"], edit["fix"]].append((edit["score"], int(ok)))
    output = {}
    for (provider, fix), total in sorted(errors.items()):
        values = points[provider, fix]
        buckets = defaultdict(list)
        for confidence, ok in values:
            buckets[confidence].append(ok)
        hits, count, ap = 0, 0, 0.
        for confidence in sorted(buckets, reverse=True):
            added = sum(buckets[confidence])
            hits += added
            count += len(buckets[confidence])
            ap += added * hits / count / total
        grid = {}
        for threshold in GRID:
            kept = [ok for confidence, ok in values if confidence > threshold]
            grid[str(threshold)] = [sum(kept), len(kept)]
        output[provider+"_"+fix] = dict(errors=total, ap=ap, counts=grid)
    return dict(macro_ap=sum(v["ap"] for v in output.values())/len(output), curves=output)


@torch.inference_mode()
def evaluate(stage, path, prefix):
    torch.set_num_threads(1)
    if stage == "teacher":
        from teacher_reference import TeacherReference
        model = TeacherReference(path)
    else:
        model = checkpoint(path)
    rows = captures()
    processor = sentencepiece.SentencePieceProcessor(model_file=str(LOCAL/"english.model"))
    edges, table = set(vocabulary()), read_table(TABLE)
    for row in rows:
        row[stage] = proposals(model, processor, edges, table, row["inlineText"])[0]
    save(RUN/(prefix+".predictions.json"), rows)
    result = curve(rows, stage)
    save(RUN/(prefix+".curve.json"), result)
    print(prefix, result["macro_ap"], {k: v["ap"] for k,v in result["curves"].items()})
    return result["macro_ap"]


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stage", choices=["teacher", "student", "w8", "fp"])
    parser.add_argument("--epoch", type=int, default=1)
    args = parser.parse_args()
    if args.stage in ("teacher", "student"):
        prefix = args.stage if args.epoch == 1 else f"{args.stage}-{args.epoch}"
        evaluate(args.stage, RUN/(prefix+".npz"), prefix)
    else:
        result = curve(json.loads((RUN/"proposals.json").read_text()), args.stage)
        save(RUN/(args.stage+".curve.json"), result)
        print(result["macro_ap"])
