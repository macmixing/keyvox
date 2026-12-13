"""Create training JSONL and separate calibration checks from authenticated inputs."""
import json
import random

from dataset import DATA, LOCAL, PANEL, TABLE, WINDOWS, check_inputs, digest, save
from calibration import CONFIG, budgets, calibrate, dev
from candidates import load
from labels import apply
from leakage import tokens
from measurement import measured, profile, shifted
from overlap import Overlap
from sampling import draw
from synthesize import Generator


def verify(path, generator, expected, blocked):
    got, later, negatives = [], 0, 0
    lexicon = generator.lexicon
    with WINDOWS.open("rb") as corpus, path.open() as lines:
        for line in lines:
            row = json.loads(line)
            corpus.seek(row["offset"])
            original = json.loads(corpus.readline())["text"]
            if ("\n" in row["text"] or any(
                    apply(row, lexicon, generator.heard.sequences, paragraph=variant) != original
                    for variant in (False, True))):
                raise ValueError(f"Replay failed at {row['offset']}")
            blocked.check(tokens(row["text"]))
            got.append(measured(row, lexicon))
            later += shifted(row)
            negatives += len(row["keep_original"])
    actual = profile(got)
    clean = actual["joint"].pop("0:0:0", 0)
    if (actual != profile(expected) or not later or not negatives
            or abs(len(got) * CONFIG["clean_fraction"] - clean) > 1):
        raise ValueError("Calibration, multi-edit or negative coverage failed")
    return dict(**actual, clean=clean, round_trips=len(got), multiple_later_edits=later,
                keep_original=negatives, sha256=digest(path))


def main():
    check_inputs()
    manifest = json.loads((DATA / "inventory.json").read_text())
    index = LOCAL / "inventory.json"
    if digest(index) != manifest["inventory_sha256"] or digest(TABLE) != manifest["table_sha256"]:
        raise ValueError("Rebuild the English inventory")
    inventory = json.loads(index.read_text())
    rates, shapes, expanded, exposure = dev()
    rng = random.Random(CONFIG["seed"])
    generator = Generator(*load(), inventory["counts"], rng)
    blocked = Overlap(PANEL)
    training = calibrate(rates, shapes, rng, inventory["locations"])
    report = {"targeted": profile(budgets(shapes))}
    for name, requests, words in (
            ("training", training, exposure * CONFIG["repetitions"]),
            ("expanded", list(budgets(expanded)), None),
            ("random", list(budgets(rates)), None)):
        records = list(draw(generator, inventory, requests, blocked, words))
        rng.shuffle(records)
        path = LOCAL / f"{name}.pending"
        with path.open("w") as out:
            for row in records:
                print(json.dumps(row, ensure_ascii=False, separators=(",", ":")), file=out)
        report[name] = verify(path, generator, requests, blocked)
        if words:
            report[name]["words"] = words
        path.replace(LOCAL / f"{name}.jsonl")
        print(name, report[name]["round_trips"], flush=True)
    save(DATA / "calibration.json", report)


if __name__ == "__main__":
    main()
