"""Tie the verified shards and measured distributions to their build inputs."""
from dataset import DATA, TABLE, digest, save
from calibration import budgets, dev
from measurement import profile


def lineage():
    return {path.name: digest(path) for path in (
        DATA / "english.json", DATA / "inventory.json", DATA / "corruption.json",
        DATA / "contexts.json", DATA / "selection.json", TABLE)}


def results(training):
    rates, shapes, expanded, words = dev()
    random = profile(budgets(rates))
    random["words"] = words
    return dict(random=random, targeted=profile(budgets(shapes)),
                expanded=profile(budgets(expanded)), training=training)


def publish(training, shards):
    save(DATA / "calibration.json", results(training))
    save(DATA / "shards.json", dict(inputs=lineage(), calibration_sha256=digest(DATA / "calibration.json"),
                                   **shards))
