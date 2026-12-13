"""Extend only from corpus spellings. Audit-only predictions never enter the index."""
from collections import Counter, defaultdict
import json
from pathlib import Path
import subprocess
import tempfile
import unicodedata

from inputs import excluded, key
from lexicon import SPELLING, dictionary, write
from pins import WORK
from phrases import inventory, spans
from phones import lookup, normalized, supported
from similarity import VOWELS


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
        command = [WORK / "fst/bin/phonetisaurus-g2pfst", f"--model={WORK / 'english.fst'}",
                   f"--wordlist={path}", "--print_scores=false"]
        result = subprocess.check_output(command, text=True)
        readings = dictionary(line for line in result.splitlines() if len(line.split()) > 1)
        # An all-silent best path is possible. Request alternatives only for
        # those spellings and retain the first nonempty pronunciation.
        if missing_forms := aliases.keys() - readings.keys():
            path.write_text("".join(w + "\n" for w in sorted(missing_forms)))
            retry = subprocess.check_output([*command, "--nbest=8"], text=True)
            for line in retry.splitlines():
                if len(line.split()) > 1:
                    for word, variants in dictionary([line]).items():
                        readings.setdefault(word, variants)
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


def preferred(word, predicted, dictionary, names):
    """Reuse attested accent-folded variants and repair silent abbreviations."""
    if not word.isascii() and not word.isupper() and spelling(word) in dictionary:
        return dictionary[spelling(word)]
    if not any(phone[-1].isdigit() for phones in predicted for phone in phones):
        return spell(word.upper(), names) or predicted
    return predicted


def usable(span, lexicon, generated):
    """Reject styled text, isolated accent marks and unsyllabic predictions."""
    for word in span.split():
        if not word.isascii() and (len(word) == 1 or unicodedata.normalize("NFKC", word) != word):
            return False
        form = lookup(word, lexicon)
        if form in generated and not any(p in VOWELS for v in lexicon[form] for p in v):
            return False
    return True


def supplement(vocabulary, lexicon, generated, names):
    # Decide which surfaces need letter names before adding lowercase readings.
    initials = {word for word in vocabulary if word.isupper() and not excluded(word)
                and (key(word) in generated or key(word) not in lexicon)}
    extra = predict({key(w) for w in vocabulary if key(w) not in lexicon})
    for word in initials:
        reading = spell(word, names)
        if not reading and SPELLING.fullmatch(spelling(word)):
            # A contraction or accented word need not be an initialism.
            reading = extra.get(key(word)) or lexicon.get(key(word))
        if reading:
            extra[word] = reading
    return extra


def panel_lexicon(rows):
    """Supply readings for measurement or class learning, never span counts."""
    with (WORK / "lexicon.tsv").open() as source:
        base = dictionary(source)
    generated = set((WORK / "oov.txt").read_text().splitlines())
    vocabulary = {w for row in rows for k in ("heard", "intended") for w in row[k]}
    names = letter_names(base)
    extra = supplement(vocabulary, base, generated, names)
    return {w: preferred(w, extra.get(w) or base[w], base, names)
            if w in generated or w in extra else base[w]
            for w in vocabulary | set(map(key, vocabulary)) if w in base or w in extra}


def load(directory=WORK):
    with (directory / "lexicon.tsv").open() as source:
        base = dictionary(source)
    names = letter_names(base)
    generated = set((directory / "oov.txt").read_text().splitlines())
    lexicon = {w: normalized(preferred(w, v, base, names) if w in generated else v)
               for w, v in base.items()}
    with (directory / "supplement.tsv").open() as source:
        additional = {word: normalized(preferred(word, [reading.split()], base, names)) for word, reading in
                      (line.rstrip().split("\t") for line in source)}
    return lexicon | additional, generated | additional.keys()


def prepare():
    with (WORK / "lexicon.tsv").open() as source:
        lexicon = dictionary(source)
    windows = WORK / "windows.jsonl"
    with windows.open() as rows:
        vocabulary = {word for line in rows for _, _, word in spans(json.loads(line)["text"], lexicon)}
    generated = set((WORK / "oov.txt").read_text().splitlines())
    extra = supplement(vocabulary, lexicon, generated, letter_names(lexicon))
    write(WORK / "supplement.tsv", extra)
    print(len(extra), "corpus-derived pronunciations", flush=True)
    lexicon, generated = load()
    missing = Counter()
    for word in vocabulary:
        if (word in lexicon or key(word) in lexicon) and supported([word], generated, lexicon):
            continue
        if any(c.isnumeric() for c in word):
            missing["numeric or mixed"] += 1
        elif not SPELLING.fullmatch(spelling(word)):
            missing["outside English alphabet"] += 1
        elif excluded(spelling(word)) or excluded(word):
            missing["filtered"] += 1
        elif word.isupper():
            missing["unsupported letter sequence"] += 1
        else:
            raise ValueError("English vocabulary has an unpronounced spelling")
    print(len(vocabulary), "distinct surfaces, unavailable:", missing, flush=True)
    inventory_counts = inventory(windows, lexicon)
    counts = {s: n for s, n in inventory_counts.items() if supported(s.split(), generated, lexicon)}
    (WORK / "counts.json").write_text(json.dumps(counts))
    print(len(counts), "eligible spans")


if __name__ == "__main__":
    prepare()
