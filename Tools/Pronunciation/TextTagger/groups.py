"""Join variant streams across arbitrary word boundaries and rank whole alternatives."""
from collections import defaultdict

from inputs import key
from phones import edits, reduction, streams

LIMIT = 8


def groups(counts, lexicon, rules):
    index = defaultdict(list)
    for span in counts:
        for stream in streams(span.split(), lexicon):
            index[stream].append(span)

    edges = defaultdict(dict)

    def offer(heard, target, rule=None):
        if key(heard) == key(target):
            return
        # A matching outer word is context. The smaller span already carries this edit.
        if (key(heard.partition(" ")[0]) == key(target.partition(" ")[0]) or
                key(heard.rpartition(" ")[2]) == key(target.rpartition(" ")[2])):
            return
        if rule:
            support = rules.get(reduction(rule, heard, target), 0)
            if not support:
                return
            rank = (1, -support, -counts[target], target)
        else:
            rank = (0, 0, -counts[target], target)
        choices = edges[heard]
        if target not in choices or rank < choices[target]:
            choices[target] = rank

    for stream, spans in index.items():
        for heard in spans:
            for target in spans:
                offer(heard, target)
        # At least two phones must survive a near match.
        for other, rule in edits(stream):
            if len(other) < 2 or other not in index:
                continue
            for heard in spans:
                for target in index[other]:
                    offer(heard, target, rule)
                    if rule.startswith("drop-"):
                        offer(target, heard, "add-" + rule[5:])

    return {heard: sorted(choices, key=choices.get)[:LIMIT] for heard, choices in edges.items()}
