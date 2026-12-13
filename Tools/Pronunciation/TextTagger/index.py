"""Stream the candidate search through the native batch index."""
from itertools import product
from pathlib import Path
import subprocess
import tempfile

from inputs import key
from phones import lookup
from pins import HERE
from rules import encode, masks, shape


def pairs(spans, lexicon, rules):
    with tempfile.TemporaryDirectory() as tmp:
        binary = Path(tmp) / "index"
        subprocess.run(["xcrun", "clang++", "-std=c++17", "-O3", HERE / "CandidateIndex.cpp",
                        "-o", binary], check=True)
        patterns = Path(tmp) / "patterns"
        with patterns.open("w") as out:
            for a, b, prefix, suffix, x, y in sorted(rules):
                print(a, b, int(prefix), int(suffix), masks(x), masks(y), file=out)
        readings = {word: sorted(map(encode, variants)) for word, variants in lexicon.items()}
        ids = {key(word): i for i, word in enumerate(readings)}
        with tempfile.TemporaryFile(mode="w+") as source:
            for span in spans:
                parts = span.split()
                words = [lookup(w, readings) for w in parts]
                variants = product(*(readings[w] for w in words))
                print(shape(parts), ids[key(words[0])], ids[key(words[-1])],
                      " ".join(map("".join, variants)), file=source)
            source.seek(0)
            with subprocess.Popen([binary, patterns], stdin=source, stdout=subprocess.PIPE,
                                  text=True) as process:
                for line in process.stdout:
                    a, b = map(int, line.split())
                    yield spans[a], spans[b]
                if process.wait():
                    raise RuntimeError("Candidate index failed")
