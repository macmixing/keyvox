import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from baseline import events
from panel import digest, exclusion, listeners, manifest, votes


class PanelTests(unittest.TestCase):
    def setUp(self):
        directory = TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.file = self.root / "dev.jsonl"
        self.clip = dict(id="a", source="yodas2", origin="u", speaker="s", sha256="h", split="dev")

    def test_holdout_rejected_before_reading_capture(self):
        self.file.write_text(json.dumps(dict(self.clip, split="test")))
        with self.assertRaises(ValueError):
            events(self.root)

    def test_cross_split_aliases_and_anonymous_speech(self):
        for field in ("speaker", "origin", "sha256"):
            other = dict(id="b", source="yodas2", origin="v", speaker="t", sha256="i", split="test")
            other[field] = self.clip[field]
            self.file.write_text("\n".join(map(json.dumps, [self.clip, other])))
            with self.assertRaises(ValueError):
                manifest(self.file)
        for source, split in [("fleurs", "test"), ("voxpopuli", "dev")]:
            self.file.write_text(json.dumps(dict(self.clip, source=source, split=split, speaker=None)))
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
