"""Measure alternative ranking, keep decisions and context support before suppression."""
import argparse
from collections import Counter, defaultdict
import json

from rapidfuzz.distance import Levenshtein
import sentencepiece
import torch

from dev import RUN, anchors, captures, words
from examples import LOCAL, TABLE, read_table
from alignment import ellipsis
from export import matches_for
from index_table import vocabulary
from labels import before
from phrases import spans
from select_text import SELECTED
from teacher_reference import TeacherReference


def samples():
    for row in captures():
        mapping = dict(anchors(words(row["processedText"]), words(row["inlineText"])))
        targets = {}
        for error in row["errors"]:
            if error["fix"] == "sound":
                a = mapping[error["index"]]
                targets[a, a+error["heard_count"]] = " ".join(error["intended"]).replace("’", "'")
        yield row["provider"], row["inlineText"], targets
    for row in json.loads((RUN/"validation.json").read_text()):
        yield "synthetic", row["text"], {(i, j): t for i, j, t in row["sound"]}


def context_counts(pairs):
    relevant = {edge for left, right, _ in pairs for edge in (left, right)}
    counts = Counter()
    with SELECTED.open() as lines:
        for line in lines:
            tokens = words(json.loads(line)["text"].lower())
            counts.update(edge for edge in zip(tokens, tokens[1:]) if edge in relevant)
    return counts


@torch.inference_mode()
def report(path):
    torch.set_num_threads(2)
    model = TeacherReference(path)
    margin = model.params["margin"].item()
    processor = sentencepiece.SentencePieceProcessor(model_file=str(LOCAL/"english.model"))
    edges, table = set(vocabulary()), read_table(TABLE)
    frequencies = json.loads((LOCAL/"inventory.json").read_text())["counts"]
    totals = defaultdict(Counter)
    proposals = defaultdict(list)
    pairs = []
    for group, text, truth in samples():
        stats = totals[group]
        parts = list(spans(text, edges))
        matches = [m for m in matches_for(text, parts, table) if not ellipsis(before(text, parts, m[0]))]
        names = {(a, b): heard for a, b, heard, _ in matches}

        def observe(logits, fix, a, b, choices):
            if fix != "sound":
                return
            intended = truth.get((a, b))
            target = choices.index(intended)+1 if intended in choices else 0
            best = 1+int(logits[1:].argmax())
            winner = int(logits.argmax())
            stats["spans"] += 1
            if winner:
                proposals[group].append((float(logits.softmax(0)[winner]), winner == target))
            if not target:
                return
            heard = names[a, b]
            stats["eligible"] += 1
            stats["first_in_table"] += target == 1
            stats["first_alternative"] += target == best
            stats["keep"] += winner == 0
            stats["exact"] += winner == target
            stats["without_margin"] += best == target and float(logits[best]) > float(logits[0])-margin
            stats["more_common"] += frequencies.get(heard, 0) >= frequencies.get(intended, 0)
            stats["similar"] += Levenshtein.normalized_distance(heard.casefold(), intended.casefold()) < .4
            if a and b < len(parts):
                stats["interior"] += 1
                for name, phrase in (("heard", heard), ("intended", intended)):
                    seq = phrase.lower().split()
                    pairs.append(((parts[a-1][2].lower(), seq[0]), (seq[-1], parts[b][2].lower()), (group, name)))

        model(processor, text, parts, matches, [], observe)

    counts = context_counts(pairs)
    for left, right, (group, name) in pairs:
        totals[group][name+"_both_edges"] += bool(counts[left] and counts[right])
    print("Keep margin", margin)
    for group, stats in totals.items():
        hits = area = 0
        for n, (_, correct) in enumerate(sorted(proposals[group], reverse=True), 1):
            if correct:
                hits += 1
                area += hits/n
        print(group, dict(stats), "proposals", len(proposals[group]), "AP", area/stats["eligible"])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("checkpoint")
    report(parser.parse_args().checkpoint)
