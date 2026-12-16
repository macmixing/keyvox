"""Write what an open language model is asked about every period label that calls for an edit.

A reference that runs two sentences together labels a correct period as wrong. For each such label both
readings of the place go to `open_model_likelihood.py`: the engine's words around it and the reference's
own. `dictation_heads.py` keeps the period where the model does not back the label."""
import argparse
from concurrent.futures import ProcessPoolExecutor
import json
import os
from pathlib import Path

import dictation_examples as examples
from alignment import WORD, anchors, words
from dictation_examples import KEEP, batches, captures, labeled, references


def key(capture, word, reading):
    return f"{capture['provider']}|{capture['id']}|{word}|{reading}"


def place(text, reference, index):
    """Both sides of the place in the reference where the transcript has the word `index`."""
    heard, ref = words(text), words(reference)
    pairs = [(-1, -1), *anchors(heard, ref), (len(heard), len(ref))]
    left = max(pair for pair in pairs if pair[0] < index)
    right = min(pair for pair in pairs if pair[0] >= index)
    if right[0] == index and right[1] < len(ref):
        j = right[1]
    elif left[0] == index - 1 and left[1] >= 0:
        j = left[1] + 1
    else:
        j = min(len(ref) - 1, max(1, round((left[1] + right[1]) / 2)))
    if not 0 < j < len(ref):
        return None
    found = [match.span() for match in WORD.finditer(reference)]
    return reference[:found[j - 1][1]], reference[found[j][0]:]


def keeps_capital(word, reference):
    """Whether the reference writes the word with a capital and never without one."""
    seen = set(words(reference))
    return word in seen and word[:1].isupper() and word.lower() not in seen


def checks(batch):
    """The questions of some capture files and their references."""
    files, reference_path = batch
    periods = {}
    for capture in captures(files):
        reference = references(reference_path).get(capture["id"])
        if not reference:
            continue
        text, reference = capture["inlineText"], reference["text"]
        parts, classes, _ = labeled(capture, reference)
        for i, label in classes.items():
            if label == KEEP:
                continue
            engine = text[:parts[i - 1][1]], text[parts[i][0]:]
            for reading, (left, right) in (("e", engine), ("r", place(text, reference, i) or engine)):
                first = WORD.search(right)
                keep = bool(first) and keeps_capital(first.group(), reference)
                periods[key(capture, i, reading)] = [left, right, keep]
    return periods


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--captures", type=Path, nargs=2, required=True, metavar=("CAPTURES", "REFERENCES"),
                        action="append", help="Training captures; repeat to pool sources")
    parser.add_argument("--workers", type=int, default=os.cpu_count())
    parser.add_argument("--out", type=Path, required=True, help="The questions file to write")
    args = parser.parse_args()
    periods = {}
    with ProcessPoolExecutor(args.workers, initializer=examples.load, initargs=(None,)) as pool:
        for found in pool.map(checks, batches(args.captures)):
            periods.update(found)
    args.out.write_text(json.dumps(periods))
    print(f"{len(periods) // 2} periods")


if __name__ == "__main__":
    main()
