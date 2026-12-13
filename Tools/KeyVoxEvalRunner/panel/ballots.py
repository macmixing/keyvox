"""Issue independent batches and bind each response to exactly the evidence it covers."""
import hashlib
import json
import re


def digest(items):
    payload = json.dumps(items, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
    return hashlib.sha256(payload.encode()).hexdigest()


def write_request(path, instructions, items):
    schema = {"sha256": digest(items), "votes": {"<id>": True}}
    path.write_text(instructions + "\nReturn only JSON with this exact sha256 and every ID in votes: "
                    + json.dumps(schema) + "\n" + json.dumps(items, ensure_ascii=False))


def requests(path, instructions, items, size, clips):
    if size is not None and size <= 0:
        raise ValueError("Batch size must be positive")
    groups = {}
    for uid, item in items.items():
        batch = clips[item.get("id", uid)].get("batch", "")
        if not re.fullmatch(r"[A-Za-z0-9_-]*", batch):
            raise ValueError(f"Invalid panel batch: {batch}")
        groups.setdefault(batch, []).append(uid)
    if size is None and not any(groups):
        write_request(path, instructions, items)
        return
    directory = path.with_suffix("")
    directory.mkdir()
    for batch, keys in groups.items():
        prefix = f"{batch}-" if batch else ""
        limit = size or len(keys)
        for start in range(0, len(keys), limit):
            part = {uid: items[uid] for uid in keys[start:start + limit]}
            write_request(directory / f"{prefix}{start:06}.txt", instructions, part)


def unique_fields(pairs):
    obj = {}
    for key, value in pairs:
        if key in obj:
            raise ValueError(f"Duplicate field: {key}")
        obj[key] = value
    return obj


def read_ballot(path, items, used):
    ballot = {}
    files = sorted(path.glob("*.json")) if path.is_dir() else [path]
    for file in files:
        resolved = file.resolve()
        if resolved in used:
            raise ValueError("Expected independent text ballots")
        used.add(resolved)
        document = json.loads(file.read_text(), object_pairs_hook=unique_fields)
        part = document.get("votes")
        if not isinstance(part, dict) or not part.keys() <= items.keys() or part.keys() & ballot.keys():
            raise ValueError(f"Invalid or overlapping ballot: {file}")
        if document.get("sha256") != digest({uid: items[uid] for uid in part}):
            raise ValueError(f"Ballot does not match current evidence: {file}")
        for uid, choice in part.items():
            if items[uid].get("action") == "judge":
                if choice is not False and choice not in ("remove", "replace_with_comma"):
                    raise ValueError(f"Missing boundary decision: {uid}")
            elif type(choice) is not bool:
                raise ValueError(f"Invalid vote: {uid}")
        ballot.update(part)
    if ballot.keys() != items.keys():
        raise ValueError(f"Incomplete ballot: {path}")
    return ballot


def votes(paths, items):
    if len(paths) != 3 or len({p.resolve() for p in paths}) != 3:
        raise ValueError("Expected three independent text ballots")
    used = set()
    ballots = [read_ballot(path, items, used) for path in paths]
    return {uid: ballots[0][uid] for uid in items
            if ballots[0][uid] and all(b[uid] == ballots[0][uid] for b in ballots)}
