"""Bind blinded English dev ballots to one downstream edit at a time."""
from collections import Counter
import hashlib
import json
import random

from dataset import save
from dev import RUN, correct, recovered, underlying

VOTERS = 3


class Audit:
    def __init__(self):
        self.pending = {}
        self.votes = {}
        self.reconsidered = {}
        self.directory = RUN/"ballots"
        self.directory.mkdir(exist_ok=True)
        for path in self.directory.glob("*.json"):
            if path.stem.endswith("-pairs"):
                continue
            packet = json.loads(path.read_text())
            for token, verdict in packet.items():
                reviewer = int(path.stem.split("-")[-1])
                if reviewer not in range(VOTERS) or verdict not in ("A", "B", "equal"):
                    raise ValueError(path)
                group = self.reconsidered if path.stem.startswith("adjudicate-") else self.votes
                votes = group.setdefault(token, {})
                if reviewer in votes and votes[reviewer] != verdict:
                    raise ValueError(f"Conflicting votes for {token}")
                votes[reviewer] = verdict

    def classify(self, row, result, index):
        edit = result["edits"][index]
        without = result["withoutEdit"][index]
        if row["processedText"] != result["before"]:
            raise ValueError(f"Post-processing drift on {row['id']} {row['provider']}")
        if without == result["after"]:
            return "unnecessary"
        error = underlying(row, edit)
        if correct(row, edit, error) and recovered(row, result["after"], error, result["edits"]):
            return "full"
        if result["after"] == row["gold"]:
            return "helpful_other"
        identity = [row["provider"], row["id"], edit, without, result["after"], row["gold"]]
        token = hashlib.sha256(json.dumps(identity, sort_keys=True).encode()).hexdigest()
        sides = ["before", "after"]
        random.Random(token).shuffle(sides)
        votes = self.votes.get(token, {})
        if len(set(votes.values())) == VOTERS:
            votes = self.reconsidered.get(token, {})
        if len(votes) < VOTERS:
            pair = dict(before=without, after=result["after"])
            self.pending[token] = dict(A=pair[sides[0]], B=pair[sides[1]], reference=row["gold"],
                                       fix=edit["fix"], position=edit["index"])
            return None
        winner, majority = Counter(votes.values()).most_common(1)[0]
        if majority <= VOTERS//2:
            raise ValueError("Unresolved edit " + token)
        return "unnecessary" if winner == "equal" else (
            "helpful_other" if sides["AB".index(winner)] == "after" else "harmful")

    def require_votes(self):
        save(RUN/"blind.json", self.pending)
        if self.pending:
            raise ValueError(f"{len(self.pending)} edits need independent text votes")


def indirect_cases(row, result, credited_cases):
    # Removing a false split can prevent the post-processor from introducing
    # a capital on an already lowercase raw word. Check the ablation too.
    for index, edit in enumerate(result["edits"]):
        if edit["fix"] != "boundary":
            continue
        case = underlying(row, dict(edit, fix="casing"))
        if not case or case["index"] in credited_cases:
            continue
        rest = result["edits"][:index] + result["edits"][index+1:]
        if (recovered(row, result["after"], case, result["edits"])
                and not recovered(row, result["withoutEdit"][index], case, rest)):
            yield case
            credited_cases.add(case["index"])
