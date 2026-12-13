"""Feed contiguous corpus runs and word readings to the native span join."""
import os
from pathlib import Path
import subprocess
import tempfile

from inputs import key
from phones import lookup, supported
from phrases import FLOOR, runs
from pins import HERE
from pronunciations import usable
from rules import encode, masks, shape


def prepare(documents, lexicon, generated, directory):
    words = {}
    with (directory / "tokens").open("w") as out:
        for text in documents:
            for seq in runs(text, lexicon):
                print(*(words.setdefault(w, len(words) + 1) for w in seq), 0, file=out)
    identities = {}
    with (directory / "words").open("w") as out:
        print(len(words), file=out)
        for word in words:
            variants = lexicon[lookup(word, lexicon)]
            identity = identities.setdefault(key(word), len(identities) + 1)
            valid = supported([word], generated, lexicon) and usable(word, lexicon, generated)
            print(identity, shape([word]), *sorted(map(encode, variants)) if valid else ["-"], file=out)
    return [""] + list(words)


def join(directory, rules, floor):
    binary = directory / "paths"
    subprocess.run(["xcrun", "clang++", "-std=c++17", "-O3", HERE / "PathJoin.cpp",
                    "-o", binary], check=True)
    patterns = directory / "rules"
    with patterns.open("w") as out:
        for a, b, prefix, suffix, x, y in sorted(rules):
            print(a, b, int(prefix), int(suffix), masks(x), masks(y), file=out)
    with (directory / "neighbors").open("w") as out:
        subprocess.run([binary, patterns, str(floor), directory / "words", directory / "tokens"],
                       stdout=out, check=True)


def pairs(documents, lexicon, generated, rules, floor=FLOOR):
    with tempfile.TemporaryDirectory() as tmp:
        directory = Path(tmp)
        words = prepare(documents, lexicon, generated, directory)
        join(directory, rules, floor)
        yield from neighbors(directory, words)


def neighbors(directory, words):
    path = directory / "neighbors"
    # Native workers may discover the same pair along multiple paths.
    subprocess.run(["sort", "-u", "-o", path, path], env=dict(os.environ, LC_ALL="C"), check=True)
    with path.open() as rows:
        for row in rows:
            pair = []
            for field in row.split("\t"):
                count, *ids = map(int, field.split())
                pair.append((" ".join(words[i] for i in ids), count))
            yield pair
