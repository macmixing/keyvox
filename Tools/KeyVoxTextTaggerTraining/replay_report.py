"""Count the right and wrong edits in TaggerReplay output, judged against human references."""
import argparse
from collections import Counter, defaultdict
import json
from pathlib import Path

import dictation_examples as examples
from alignment import gaps, words
from dictation_examples import JOIN_AND_LOWER, KEEP, labeled, tagged
from mark_labels import ends_clause

# A word the references write in lowercase at least this often inside a sentence is a common word, not one
# that is sometimes a name.
COMMON_SHARE = 0.95


def common_words(references):
    """Words the references leave in lowercase inside a sentence."""
    seen = defaultdict(Counter)
    for row in references.values():
        heard = words(row["text"])
        for word, gap in list(zip(heard, gaps(row["text"])))[1:]:
            if not ends_clause(gap):
                seen[word.lower()][word.islower()] += 1
    return {word for word, count in seen.items() if count[True] >= COMMON_SHARE * count.total()}


def score(capture, reference, edits, common):
    """Counts of one clip: what was wrong, and the edits by outcome."""
    count = Counter()
    parts, classes, capitals = labeled(capture, reference)
    joined = {edit["index"] for edit in edits if edit["fix"] == "boundary"}
    lowered = {edit["index"] for edit in edits if edit["fix"] == "casing"}
    for i, label in classes.items():
        count["period", "wrong periods" if label != KEEP else "other periods"] += 1
        if i not in joined:
            continue
        count["period", "right" if label != KEEP else "wrong"] += 1
        if label != KEEP:
            count["next word", "right" if (i in lowered) == (label == JOIN_AND_LOWER) else "wrong"] += 1
    # The reference does not cover the words around these.
    count["period", "unclear"] += len(joined - classes.keys())
    for i, (stray, _) in capitals.items():
        kind = "common capital" if parts[i][2].lower() in common else "name-like capital"
        count[kind, "wrong capitals"] += stray
        if i in lowered:
            count[kind, "right" if stray else "wrong"] += 1
    count["common capital", "unclear"] += len(lowered - joined - capitals.keys())
    return count


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("references", type=Path, nargs="+", help="References files of the replayed sources")
    parser.add_argument("--replay", type=Path, nargs=2, action="append", required=True, metavar=("CAPTURES", "REPLAY"))
    args = parser.parse_args()
    references = {}
    for path in args.references:
        references.update(json.loads(path.read_text()))
    examples.load(None)
    common = common_words(references)
    totals = defaultdict(Counter)
    for files in args.replay:
        captures, replays = (json.loads(path.read_text()) for path in files)
        edits = {(row["id"], row["provider"]): row["edits"] for row in replays}
        for capture in captures:
            reference = references.get(capture["id"])
            if not reference or not tagged(capture):
                continue
            found = score(capture, reference["text"], edits.get((capture["id"], capture["provider"]), []), common)
            for source in ("all", reference["speaker"].split(":")[0]):
                totals[capture["provider"], source].update(found)
                totals[capture["provider"], source]["clips", "clips"] += 1
    for (engine, source), count in sorted(totals.items()):
        print(f"{engine} {source}: {count['clips', 'clips']} clips")
        for kind, mistakes in (("period", "wrong periods"), ("next word", None), ("common capital", "wrong capitals"),
                               ("name-like capital", "wrong capitals")):
            right, wrong, unclear = (count[kind, outcome] for outcome in ("right", "wrong", "unclear"))
            line = f"  {kind}: right {right} wrong {wrong}"
            if unclear:
                line += f" unclear {unclear}"
            if right + wrong:
                line += f", correct {right / (right + wrong):.1%}"
            if mistakes and count[kind, mistakes]:
                line += f", fixed {right / count[kind, mistakes]:.1%} of {count[kind, mistakes]}"
            print(line)


if __name__ == "__main__":
    main()
