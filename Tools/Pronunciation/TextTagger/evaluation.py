"""Frozen clip-disjoint dev split and complete, cased candidate recall."""
from collections import Counter, defaultdict
import hashlib
import json

PHASE_ONE = {
    "dev": "65750f5760f92c6cad279e4e1116dd67a855f55a015bcf52f6aa2062eea9a471",
    "test": "347782528e25b0d687ec9e791dedae2e853940a8fffe44ecc55118a54ffcb397",
    "sound": "3991341cd4aeb4e14a06aa5b1c0a11b151bd6fa30fcb17b5f99c91ddeac45e41",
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


def direction(row):
    return tuple("many" if row[k + "_count"] > 1 else "one" for k in ("heard", "intended"))


def split(panel):
    dev = references(panel, "dev")
    rows = [r for r in json.loads((panel / "errors.json").read_text()) if r["fix"] == "sound"]
    verify("sound", [(r["id"], r["provider"], r["index"], r["target"], r["heard"], r["intended"])
                     for r in rows])
    by_clip = defaultdict(list)
    for row in rows:
        if row["id"] not in dev or any(len(row[k]) != row[k + "_count"] for k in ("heard", "intended")):
            raise ValueError("Unexpected dev span")
        by_clip[row["id"]].append(row)
    # First SHA-256 seed balancing all four directions within one error in Phase 1.
    order = sorted(by_clip, key=lambda clip: hashlib.sha256(f"1829/{clip}".encode()).digest())
    ordered = [r for clip in order for r in by_clip[clip]]
    mid = len(ordered) // 2
    fit, held = ordered[:mid], ordered[mid:]
    a, b = Counter(map(direction, fit)), Counter(map(direction, held))
    if (len(fit) != 525 or len(held) != len(fit) or len(a) != 4 or a.keys() != b.keys()
            or fit[-1]["id"] == held[0]["id"] or any(abs(a[k] - b[k]) > 1 for k in a)):
        raise ValueError("Expected the full Phase 1 dev panel")
    return fit, held


def coverage(rows, table):
    groups = defaultdict(list)
    for row in rows:
        heard, target = (" ".join(row[k]).replace("’", "'") for k in ("heard", "intended"))
        groups[" → ".join(direction(row))].append((row["id"], target in table.get(heard, ())))
    return {name: {"hits": sum(hit for _, hit in group), "errors": len(group),
                   "clips": len({clip for clip, _ in group})} for name, group in sorted(groups.items())}
