"""Only replay the frozen English dev captures and their unanimously labeled errors."""
from collections import defaultdict
import json

from examples import RUN, digest
from dataset import DATA, MANIFEST, PANEL, save
from alignment import anchors, gaps, words
from labels import CASE, GAP


def key(row):
    return row["provider"], row["id"]


def captures():
    path = PANEL / "errors.json"
    if digest(path) != MANIFEST["random/errors.json"]:
        raise ValueError("Phase 1 errors changed")
    errors = defaultdict(list)
    for error in json.loads(path.read_text()):
        errors[key(error)].append(error)
    frozen = (DATA.parents[1] / "specs/text-tagger/TEXT_TAGGER_SPEC.md").read_text().split("## Frozen membership")[1]
    ids = set()
    for section in frozen.split("Test IDs")[0].split("```text")[1:]:
        ids.update(section.split("```")[0].split())
    rows = []
    for line in (PANEL / "dev.jsonl").read_text().splitlines():
        clip = json.loads(line)
        if clip["split"] != "dev" or clip["id"] not in ids:
            raise ValueError("Unexpected dev member")
        ids.remove(clip["id"])
        pair = json.loads((PANEL/"capture"/(clip["id"]+".json")).read_text())
        if sorted(row["provider"] for row in pair) != ["parakeet", "whisper"]:
            raise ValueError("Incomplete provider pair")
        for row in pair:
            if any(row[k] != clip[k] for k in ("id", "split", "sha256")):
                raise ValueError("Mismatched capture")
            row["gold"] = clip["gold_text"]
            row["errors"] = errors.pop(key(row), [])
            if any(e["output"] != row["processedText"] or e["gold"] != row["gold"] for e in row["errors"]):
                raise ValueError("Wrong baseline capture")
            rows.append(row)
    if ids or errors:
        raise ValueError("Incomplete dev replay")
    return rows


def underlying(row, edit):
    # Phase 1 measured processed text. Map the whole raw span, never a partial anchor.
    original = words(row["inlineText"])
    mapped = dict(anchors(original, words(row["processedText"])))
    start, end = edit["index"], edit["stop"]
    for e in row["errors"]:
        if e["fix"] != edit["fix"] or e["index"] != mapped.get(start):
            continue
        if e.get("heard_count", 1) == end-start and all(
                mapped.get(i) == e["index"]+i-start for i in range(start, end)):
            return e


def correct(row, edit, error):
    if error is None:
        return False
    if edit["fix"] == "boundary":
        return edit["value"] == error["action"]
    if edit["fix"] == "sound":
        result = edit["value"].split()
        intended = error["intended"]
    else:
        result = [CASE[edit["value"]](words(row["inlineText"])[edit["index"]])]
        intended = [error["intended"]]
    return [s.replace("’", "'") for s in result] == [s.replace("’", "'") for s in intended]


def recovered(row, after, error, edits):
    """Verify the downstream output at the original position after any length changes."""
    original = start = error["index"]
    for edit in edits:
        if edit["fix"] == "sound":
            mapped = dict(anchors(words(row["inlineText"]), words(row["processedText"])))
            if mapped.get(edit["index"], original) < original:
                start += len(words(edit["value"])) - (edit["stop"]-edit["index"])
    result = words(after)
    if error["fix"] == "boundary":
        return 0 < start < len(result) and gaps(after)[start] == GAP[error["action"]]
    target = error["intended"] if error["fix"] == "sound" else [error["intended"]]
    return [s.replace("’", "'") for s in result[start:start+len(target)]] == [s.replace("’", "'") for s in target]


if __name__ == "__main__":
    rows = captures()
    save(RUN/"captures.json", rows)
    print(len(rows), sum(len(row["errors"]) for row in rows))
