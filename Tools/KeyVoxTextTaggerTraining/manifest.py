"""Tie the verified shards and measured distributions to their build inputs."""
from dataset import DATA, TABLE, digest, save
from calibration import CONFIG, budgets, copies_per_partition, dev, inline_errors
from measurement import profile


def lineage():
    return {path.name: digest(path) for path in (
        DATA / "english.json", DATA / "inventory.json", DATA / "corruption.json",
        DATA / "contexts.json", DATA / "selection.json", TABLE)}


def verify_joint(training, templates):
    raw = profile(templates)["joint"]
    copies = copies_per_partition(training["base_windows"], raw.total()) * CONFIG["partitions"]
    expected = {key: count * copies for key, count in raw.items()}
    if training["joint"] != expected:
        raise ValueError("Emitted joint counts differ from raw random templates")


def results(training):
    rates, shapes, expanded, words = dev()
    verify_joint(training, budgets(inline_errors(rates)))
    random = profile(budgets(rates))
    random["words"] = words
    return dict(random=random, targeted=profile(budgets(shapes)),
                expanded=profile(budgets(expanded)), training=training)


def publish(training, shards):
    save(DATA / "calibration.json", results(training))
    save(DATA / "shards.json", dict(inputs=lineage(), calibration_sha256=digest(DATA / "calibration.json"),
                                   **shards))
