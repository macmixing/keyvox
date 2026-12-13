"""Bind the compact table to the exact build inputs used for miss attribution."""
import json

from pins import OUTPUT, WORK, digest
from verify import verify_table


def fingerprints():
    verify_table(OUTPUT)
    paths = [OUTPUT / "sound-alike-groups-en.tsv"]
    paths.extend(WORK / name for name in ("ranked.tsv", "counts.json", "windows.jsonl",
                                         "lexicon.tsv", "oov.txt", "supplement.tsv", "english.fst"))
    return {path.name: digest(path) for path in paths}


def record_build():
    (WORK / "build.json").write_text(json.dumps(fingerprints(), indent=2) + "\n")


def check_build():
    expected = json.loads((WORK / "build.json").read_text())
    if fingerprints() != expected:
        raise ValueError("Diagnosis requires a matching table, rankings and corpus")
    return expected["sound-alike-groups-en.tsv"]


def report_path(table_hash, final):
    if not final:
        return WORK / "fit-diagnosis.json"
    path = WORK / f"held-{table_hash}.json"
    if path.exists():
        raise FileExistsError("This table already has a reserved evaluation")
    return path
