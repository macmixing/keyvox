"""Build the English table and hash from the corpus and fitting rules."""
import json
from pathlib import Path
import sys

from evaluation import split
from groups import groups
from pins import OUTPUT, WORK, digest
from pronunciations import load
from rules import learn


def generate(panel):
    lexicon, generated = load()
    fit, _ = split(panel)
    rules = learn(fit, lexicon, generated)
    counts = json.loads((WORK / "counts.json").read_text())
    print(len(counts), "eligible spans,", len(rules), "rules", flush=True)
    table = groups(counts, lexicon, rules)
    OUTPUT.mkdir(parents=True, exist_ok=True)
    path = OUTPUT / "sound-alike-groups-en.tsv"
    with path.open("w") as out:
        for heard in sorted(table):
            print(heard, *table[heard], sep="\t", file=out)
    config = OUTPUT / "tagger_config.json"
    settings = json.loads(config.read_text()) if config.exists() else {"schema": 1}
    settings.setdefault("sound_alike_sha256", {})["en"] = digest(path)
    config.write_text(json.dumps(settings, indent=2) + "\n")
    with path.open() as rows:
        saved = {head: targets for head, *targets in (line.rstrip().split("\t") for line in rows)}
    print(len(saved), "rows,", path.stat().st_size, "bytes,", digest(path))
    with (WORK / "audit.tsv").open("w") as audit:
        for many in (False, True):
            frequent = sorted((s for s in saved if (" " in s) == many), key=lambda s: -counts[s])
            for span in frequent[:50]:
                print(counts[span], span, *saved[span], sep="\t", file=audit)


if __name__ == "__main__":
    generate(Path(sys.argv[1]))
