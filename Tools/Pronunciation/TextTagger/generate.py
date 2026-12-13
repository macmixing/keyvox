"""Build the English table, then measure the serialized result on reserved dev clips."""
import json
from pathlib import Path
import sys

from evaluation import coverage, split
from groups import groups
from pins import OUTPUT, WORK, digest
from lexicon import dictionary
from phones import learn, normalized, supported
from phrases import inventory


def generate(panel):
    with (WORK / "lexicon.tsv").open() as source:
        lexicon = {w: normalized(v) for w, v in dictionary(source).items()}
    generated = set((WORK / "oov.txt").read_text().splitlines())
    fit, held = split(panel)
    rules = learn(fit, lexicon, generated)
    counts = {s: n for s, n in inventory(WORK / "windows.jsonl", lexicon).items()
              if supported(s.split(), generated)}
    print(len(counts), "observed spans", rules, flush=True)
    (WORK / "counts.json").write_text(json.dumps(counts))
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
    print(coverage(held, saved))
    with (WORK / "audit.tsv").open("w") as audit:
        for many in (False, True):
            frequent = sorted((s for s in saved if (" " in s) == many), key=lambda s: -counts[s])
            for span in frequent[:50]:
                print(counts[span], span, *saved[span], sep="\t", file=audit)


if __name__ == "__main__":
    generate(Path(sys.argv[1]))
