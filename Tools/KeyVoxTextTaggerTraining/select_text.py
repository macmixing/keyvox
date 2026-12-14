"""Resegment pinned source windows at sentence boundaries, then sample by dev length."""
import argparse
from collections import Counter, defaultdict
import hashlib
import json
import random
import subprocess
import tempfile

from dataset import DATA, LOCAL, PANEL, WINDOWS, check_inputs, digest, save
from candidates import Index, load
from calibration import CONFIG
from leakage import tokens
from overlap import Overlap
from phrases import spans

SELECTED = LOCAL / "dictation.jsonl"
INDEX = DATA / "selection.json"


def partition(sentences, goal):
    current = []
    size = 0
    for sentence in sentences:
        n = len(tokens(sentence))
        if current and size >= goal//2 and abs(size-goal) <= abs(size+n-goal):
            yield " ".join(current)
            current, size = [], 0
        current.append(sentence)
        size += n
    if current:
        yield " ".join(current)


def split(binary, goal):
    # Retain the complete context for the longest heard sequences. Their few
    # available originals also carry the extra independently cased variants.
    table, edges = load()
    longest = max(heard.count(" ") for heard in table)
    rare = Index({t for h, choices in table.items() if h.count(" ") == longest for t in choices})
    del table
    with tempfile.TemporaryFile(mode="w+") as raw, tempfile.TemporaryFile(mode="w+") as output:
        with WINDOWS.open("rb") as corpus:
            for offset, line in enumerate(corpus):
                row = json.loads(line)
                if len(row["text"].split()) > goal:
                    print(offset, row["source"], row["text"], sep="\t", file=raw)
        raw.seek(0)
        subprocess.run([binary], stdin=raw, stdout=output, check=True)
        output.seek(0)
        def segments():
            for line in output:
                index, _, *sentences = line.rstrip("\n").split("\t")
                yield int(index), sentences
        groups = segments()
        index, sentences = next(groups, (-1, []))
        with WINDOWS.open("rb") as corpus:
            for i, line in enumerate(corpus):
                row = json.loads(line)
                text = row["text"]
                if i == index:
                    pieces = sentences
                    index, sentences = next(groups, (-1, []))
                    if (len(pieces) > 1 and " ".join(pieces) == text
                            and all(s and s[0].isupper() and not s.isupper() for s in pieces)
                            and not any(rare.matches(text, list(spans(text, edges))))):
                        for piece in partition(pieces, goal):
                            yield dict(row, text=piece)
                        continue
                yield row


def select(binary):
    check_inputs()
    blocked = Overlap(PANEL)
    rng = random.Random(CONFIG["seed"])
    with (PANEL/"dev.jsonl").open() as lines:
        dev = [json.loads(line) for line in lines]
    if not all(row["split"] == "dev" for row in dev):
        raise ValueError("Selection requires dev")
    lengths = [len(tokens(row["gold_text"])) for row in dev]
    goal = round(sum(lengths)/len(lengths))
    observed = Counter(min(n//10, 2) for n in lengths)
    counts = Counter()
    with tempfile.TemporaryFile(mode="w+b") as pool:
        for row in split(binary, goal):
            n = len(tokens(row["text"]))
            if n >= 5:
                counts[min(n//10, 2)] += 1
                pool.write(json.dumps([n, row], ensure_ascii=False).encode()+b"\n")
        pool.seek(0)
        rates = {k: min(1., observed[k]*counts[2]/(observed[2]*counts[k])) for k in counts}
        print("Lengths", counts, "retention", rates, flush=True)
        sources, words, offsets, seen = Counter(), Counter(), defaultdict(list), set()
        previous, tail = None, ()
        pending = SELECTED.with_suffix(".pending")
        with pending.open("wb") as out:
            for line in pool:
                n, row = json.loads(line)
                if rng.random() > rates[min(n//10, 2)]:
                    continue
                source = row["source"]
                if source == "libriheavy" and (words[source]+n)*100 > (words.total()+n)*15:
                    continue
                seq = tokens(row["text"])
                fingerprint = hashlib.sha256(" ".join(seq).encode()).digest()
                if fingerprint in seen:
                    continue
                doc = source, row["id"]
                joined = tail+seq if previous == doc else seq
                try:
                    blocked.check(joined)
                except ValueError:
                    continue
                previous, tail = doc, joined[-7:]
                seen.add(fingerprint)
                offsets[n].append(out.tell())
                out.write(json.dumps(row, ensure_ascii=False).encode()+b"\n")
                sources[source] += 1
                words[source] += n
    pending.replace(SELECTED)
    save(LOCAL/"selected-offsets.json", offsets)
    save(INDEX, dict(original_sha256=digest(WINDOWS), selected_sha256=digest(SELECTED),
                     offsets_sha256=digest(LOCAL/"selected-offsets.json"), seed=CONFIG["seed"],
                     goal=goal, retained=rates, windows=sources, words=words, references=blocked.count))
    print(sources, words)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("binary")
    select(parser.parse_args().binary)
