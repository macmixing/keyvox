"""Build the English table and hash from the corpus and fitting rules."""
import json
from pathlib import Path
import sys

from artifacts import record_build
from evaluation import split
from groups import groups
from path_index import pairs
from pins import OUTPUT, WORK, digest
from pronunciations import load
from rules import fitting_rules
import table


def generate(panel):
    lexicon, generated = load()
    fit, _ = split(panel)
    rules = fitting_rules(fit)
    print(len(rules), "rules", flush=True)
    with (WORK / "windows.jsonl").open() as windows:
        documents = (json.loads(line)["text"] for line in windows)
        edges = pairs(documents, lexicon, generated, rules)
        publish(groups(edges, lexicon, rules))


def publish(groups):
    ranked, counts = {}, {}
    for heard, count, choices in groups:
        ranked[heard] = choices
        counts[heard] = count
    OUTPUT.mkdir(parents=True, exist_ok=True)
    path = OUTPUT / "sound-alike-groups-en.tsv"
    pending = path.with_suffix(".pending")
    table.write(pending, ranked)
    if table.read(pending) != ranked:
        raise ValueError("Lossy table encoding")
    with (WORK / "ranked.pending").open("w") as raw:
        for heard in sorted(ranked):
            print(heard, *ranked[heard], sep="\t", file=raw)
    pending.replace(path)
    (WORK / "ranked.pending").replace(WORK / "ranked.tsv")
    config = OUTPUT / "tagger_config.json"
    settings = json.loads(config.read_text()) if config.exists() else {}
    settings["schema"] = table.SCHEMA
    settings.setdefault("sound_alike_sha256", {})["en"] = digest(path)
    config.write_text(json.dumps(settings, indent=2) + "\n")
    print(len(ranked), "rows,", sum(map(len, ranked.values())), "alternatives,",
          (WORK / "ranked.tsv").stat().st_size, "raw bytes,", path.stat().st_size, "bytes,", digest(path))
    with (WORK / "audit.tsv").open("w") as audit:
        for many in (False, True):
            frequent = sorted((s for s in ranked if (" " in s) == many), key=lambda s: (-counts[s], s))
            for span in frequent[:50]:
                print(counts[span], span, *ranked[span], sep="\t", file=audit)
    record_build()


if __name__ == "__main__":
    generate(Path(sys.argv[1]))
