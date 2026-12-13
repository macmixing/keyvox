"""Extend only from corpus spellings. Audit-only predictions never enter the index."""
from collections import Counter, defaultdict
import json
from pathlib import Path
import subprocess
import tempfile
import unicodedata

from inputs import excluded, key, words
from lexicon import SPELLING, dictionary, write
from pins import WORK
from phrases import FLOOR, inventory
from phones import normalized, supported


def spelling(word):
    decomposed = unicodedata.normalize("NFKD", key(word))
    return "".join(c for c in decomposed if not unicodedata.combining(c))


def predict(missing):
    aliases = defaultdict(set)
    for word in missing:
        form = spelling(word)
        if SPELLING.fullmatch(form) and not excluded(form) and not excluded(word):
            aliases[form].add(word)
    if not aliases:
        return {}
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "spellings"
        path.write_text("".join(w + "\n" for w in sorted(aliases)))
        result = subprocess.check_output([
            WORK / "fst/bin/phonetisaurus-g2pfst", f"--model={WORK / 'english.fst'}",
            f"--wordlist={path}", "--print_scores=false",
        ], text=True)
    readings = dictionary(result.splitlines())
    if readings.keys() != aliases.keys():
        raise ValueError("Incomplete pronunciation predictions")
    return {w: readings[form] for form in aliases for w in aliases[form]}


def letter_names(dictionary):
    return {w: reading for w, variants in dictionary.items() if len(w) == 1
            for reading in variants if any(phone.endswith("1") for phone in reading)}


def spell(word, names):
    if word.isupper() and all(c in names for c in key(word)):
        return {sum((names[c] for c in key(word)), ())}
    return set()


def corpus_lexicon(documents, lexicon, floor):
    counts = Counter()
    initials = Counter()
    generated = set((WORK / "oov.txt").read_text().splitlines())
    names = letter_names(lexicon)
    for text in documents:
        for word in words(text):
            if word.isupper() and (key(word) in generated or key(word) not in lexicon):
                initials[word] += 1
            elif key(word) not in lexicon:
                counts[key(word)] += 1
    extra = predict(w for w, n in counts.items() if n >= floor)
    for word, n in initials.items():
        if n >= floor and not excluded(word) and (reading := spell(word, names)):
            extra[word] = reading
    return extra


def load():
    with (WORK / "lexicon.tsv").open() as source:
        lexicon = {w: normalized(v) for w, v in dictionary(source).items()}
    with (WORK / "supplement.tsv").open() as source:
        additional = {word: normalized([reading.split()]) for word, reading in
                      (line.rstrip().split("\t") for line in source)}
    generated = set((WORK / "oov.txt").read_text().splitlines()) | additional.keys()
    return lexicon | additional, generated


def prepare():
    with (WORK / "lexicon.tsv").open() as source:
        lexicon = dictionary(source)
    windows = WORK / "windows.jsonl"
    with windows.open() as rows:
        extra = corpus_lexicon((json.loads(line)["text"] for line in rows), lexicon, FLOOR)
    write(WORK / "supplement.tsv", extra)
    print(len(extra), "corpus-derived pronunciations", flush=True)
    lexicon, generated = load()
    spans = inventory(windows, lexicon)
    counts = {s: n for s, n in spans.items() if supported(s.split(), generated, lexicon)}
    (WORK / "counts.json").write_text(json.dumps(counts))
    print(len(counts), "eligible spans")


if __name__ == "__main__":
    prepare()
