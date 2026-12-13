import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from baseline import events
from ballots import digest, requests, votes
from panel import exclusion, listeners, manifest


class PanelTests(unittest.TestCase):
    def setUp(self):
        directory = TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.file = self.root / "dev.jsonl"
        self.clip = dict(id="a", source="yodas2", origin="u", speaker="s", sha256="h", split="dev", selection="targeted")

    def test_holdout_rejected_before_reading_capture(self):
        self.file.write_text(json.dumps(dict(self.clip, split="test", selection="heldout")))
        with self.assertRaises(ValueError):
            events(self.root)

    def test_cross_split_aliases_and_anonymous_speech(self):
        for field in ("speaker", "origin", "sha256"):
            other = dict(id="b", source="yodas2", origin="v", speaker="t", sha256="i", split="test", selection="heldout")
            other[field] = self.clip[field]
            self.file.write_text("\n".join(map(json.dumps, [self.clip, other])))
            with self.assertRaises(ValueError):
                manifest(self.file)
        for source, split in [("fleurs", "test"), ("voxpopuli", "dev")]:
            self.file.write_text(json.dumps(dict(self.clip, source=source, split=split, speaker=None,
                                                selection="heldout" if split == "test" else "targeted")))
            with self.assertRaises(ValueError):
                manifest(self.file)

    def test_unresolved_or_different_segmentation_cannot_be_voted_in(self):
        first = dict(text="αβ", resolved=True, clean=True)
        for change in [dict(text="α β"), dict(resolved=False), dict(clean=False)]:
            self.assertIsNotNone(exclusion(self.clip, first, dict(first, **change)))
        self.assertIsNone(exclusion(self.clip, first, dict(first, text="Αβ.")))

    def test_listeners_cannot_share_files(self):
        alias = self.root / "alias"
        alias.symlink_to(self.file)
        with self.assertRaises(ValueError):
            listeners([self.file], [alias])

    def test_complete_independent_ballots_required(self):
        paths = [self.root / str(i) for i in range(3)]
        items = {"a": {"gold_text": "α"}, "b": {"action": "lowercase"}}
        for path in paths:
            path.write_text(json.dumps({"sha256": digest(items), "votes": {"a": True, "b": path != paths[0]}}))
        self.assertEqual(votes(paths, items), {"a": True})
        with self.assertRaises(ValueError):
            votes([paths[0]] * 3, items)
        for changed in [dict(items, a={"gold_text": "Α"}), dict(items, b={"action": "capitalized"})]:
            with self.assertRaises(ValueError):
                votes(paths, changed)
        paths[0].write_text(json.dumps({"sha256": digest(items), "votes": {"a": True}}))
        with self.assertRaises(ValueError):
            votes(paths, items)

    def test_batches_bind_each_subset_and_require_exact_coverage(self):
        items = {str(i): {"index": i} for i in range(3)}
        requests(self.root / "text.txt", "", items, 2, dict.fromkeys(items, {}))
        paths = [self.root / str(i) for i in range(3)]
        for path in paths:
            path.mkdir()
            for request in (self.root / "text").glob("*.txt"):
                part = json.loads(request.read_text().splitlines()[-1])
                self.assertIn(digest(part), request.read_text())
                response = {"sha256": digest(part), "votes": dict.fromkeys(part, True)}
                (path / request.with_suffix(".json").name).write_text(json.dumps(response))
        self.assertEqual(votes(paths, items), dict.fromkeys(items, True))
        last = paths[0] / "000002.json"
        duplicate = paths[0] / "extra.json"
        with self.assertRaises(ValueError):
            votes(paths, items | {"2": {"index": 3}})
        duplicate.write_text(last.read_text())
        with self.assertRaises(ValueError):
            votes(paths, items)
        for path in (last, duplicate):
            path.unlink()
        with self.assertRaises(ValueError):
            votes(paths, items)

    def test_interleaved_panel_assignments_stay_separate(self):
        clips = {str(i): {"batch": str(i % 2)} for i in range(4)}
        for kind, items in [
            ("text", dict.fromkeys(clips, {})),
            ("audit", {f"{k}-0": {"id": k} for k in clips}),
        ]:
            for size in (None, 3):
                target = self.root / f"{kind}-{size}.txt"
                requests(target, "", items, size, clips)
                files = sorted(target.with_suffix("").glob("*.txt"))
                self.assertEqual(len(files), 2)
                for i, file in enumerate(files):
                    part = json.loads(file.read_text().splitlines()[-1])
                    self.assertEqual({clips[v.get("id", k)]["batch"] for k, v in part.items()}, {str(i)})
                    self.assertEqual(len(part), 2)

    def test_duplicate_vote_fields_are_rejected_before_consensus(self):
        items = {"a": {}}
        paths = [self.root / str(i) for i in range(3)]
        ballot = json.dumps({"sha256": digest(items), "votes": {"a": True}})
        for path in paths:
            path.write_text(ballot)
        paths[0].write_text(ballot.replace('"a": true', '"a": false, "a": true'))
        with self.assertRaisesRegex(ValueError, "Duplicate field"):
            votes(paths, items)

    def test_boundary_action_requires_consensus(self):
        paths = [self.root / str(i) for i in range(3)]
        items = {"a": {"action": "judge"}}
        def cast(path, vote):
            path.write_text(json.dumps({"sha256": digest(items), "votes": {"a": vote}}))
        for path in paths:
            cast(path, "remove")
        self.assertEqual(votes(paths, items), {"a": "remove"})
        cast(paths[0], "replace_with_comma")
        self.assertEqual(votes(paths, items), {})
        cast(paths[0], True)
        with self.assertRaises(ValueError):
            votes(paths, items)
