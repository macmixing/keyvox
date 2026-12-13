"""English dictionary for sound streams, preserving stress and alternate readings."""
from collections import defaultdict
from pathlib import Path
import re
import subprocess
import tarfile
import tempfile

from pins import HERE, SOURCES, WORK
from inputs import excluded, key

SPELLING = re.compile("'?[a-z]+(?:'[a-z]+)*'?")


def dictionary(lines):
    entries = defaultdict(set)
    for line in lines:
        fields = line.partition("#")[0].split()
        if not fields:
            continue
        word = re.sub(r"\(\d+\)$", "", key(fields[0]))
        if SPELLING.fullmatch(word) and not excluded(word):
            if len(fields) == 1:
                raise ValueError("Missing pronunciation")
            entries[word].add(tuple(fields[1:]))
    return entries


def write(path, entries):
    with path.open("w") as out:
        for word, readings in sorted(entries.items()):
            for phones in sorted(readings):
                print(word, " ".join(phones), sep="\t", file=out)


def scowl():
    with tempfile.TemporaryDirectory() as tmp:
        with tarfile.open(SOURCES / "scowl") as archive:
            archive.extractall(tmp, filter="data")
        src, = Path(tmp).glob("wordlist-*")
        subprocess.run(["make"], cwd=src, check=True, stdout=subprocess.DEVNULL)
        raw = subprocess.check_output(["./scowl", "--db", "scowl.db", "word-list",
                                       "95", "A", "2", "--deaccent"], cwd=src, text=True)
        return {word for word in key(raw).splitlines() if SPELLING.fullmatch(word)
                and not excluded(word)}


def build():
    base = dictionary((SOURCES / "cmudict").read_text().splitlines())
    write(WORK / "train.tsv", base)
    missing = scowl() - base.keys()
    (WORK / "oov.txt").write_text("".join(w + "\n" for w in sorted(missing)))
    print(len(base), "CMUdict spellings,", len(missing), "SCOWL OOVs", flush=True)
    predictions = WORK / "predictions.tsv"
    subprocess.run([HERE.parent / "train_g2p.sh", "--text-tagger", WORK / "train.tsv",
                    WORK / "oov.txt", predictions], check=True)
    extra = dictionary(predictions.read_text().splitlines())
    if extra.keys() != missing:
        raise ValueError(f"Incomplete G2P output ({len(extra)} of {len(missing)})")
    write(WORK / "lexicon.tsv", base | extra)


if __name__ == "__main__":
    build()
