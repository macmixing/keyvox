"""Frozen Phase 1 dev and test references."""
import hashlib
import json

PHASE_ONE = {
    "dev": "65750f5760f92c6cad279e4e1116dd67a855f55a015bcf52f6aa2062eea9a471",
    "test": "347782528e25b0d687ec9e791dedae2e853940a8fffe44ecc55118a54ffcb397",
}


def verify(name, records):
    if hashlib.sha256(json.dumps(sorted(records)).encode()).hexdigest() != PHASE_ONE[name]:
        raise ValueError(f"Expected frozen Phase 1 {name} data")


def references(panel, name):
    with (panel / f"{name}.jsonl").open() as lines:
        rows = [json.loads(line) for line in lines]
    records = [(r["id"], r["gold_text"]) for r in rows]
    verify(name, records)
    return dict(records)
