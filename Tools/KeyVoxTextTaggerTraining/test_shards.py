"""Exercise full coverage, supplemental quotas and on-disk integrity."""
from collections import Counter
from pathlib import Path
import random
import tempfile
import unittest
from unittest.mock import patch

import numpy as np

from calibration import CONFIG, Budget, assign_sounds, budgets, calibrate
from manifest import verify_joint
from shard_audit import summarize
from measurement import profile
import shards


class ShardTests(unittest.TestCase):
    def test_scarce_pair_keeps_requested_mass_and_joint_counts(self):
        batch = Budget(cases=("lowercase", "lowercase"), sounds=((1, 1),))
        requests = [batch] * 4
        pairs = [(1, 1), (5, 2), (5, 2), (5, 2)]
        base, extra = assign_sounds(requests, pairs, {(1, 1): 100, (5, 2): 2}, 1, random.Random(3))
        self.assertEqual(len(extra), 3)
        self.assertEqual(profile(requests)["joint"], profile(base + extra)["joint"])
        self.assertEqual(Counter(b.sounds[0] for b in base + extra), Counter(pairs))

    def test_targeted_split_mix_preserves_raw_joint_counts(self):
        def split(uid, paired, location):
            common = dict(id=uid, provider=0, index=1)
            rows = [dict(common, fix="boundary", action="replace_with_comma",
                         location=location, raw_lower=paired is None)]
            if paired:
                rows.append(dict(common, fix="casing", action="lowercase"))
            return rows

        rates = split(0, True, "in_chunk") + split(1, False, "in_chunk") + split(2, None, "in_chunk")
        rates.append(dict(id=0, provider=0, index=3, fix="casing", action="capitalized"))
        shapes = [dict(r, location="seam") for r in rates] + split(3, None, "seam")
        base, extra = calibrate(rates, shapes, random.Random(1), {}, repetitions=4)
        actual = profile(base + extra)
        self.assertEqual(actual["joint"], {"1:2:0": 4, "1:0:0": 8})
        self.assertEqual(actual["shapes"]["raw_lower"], 4)
        self.assertEqual(actual["shapes"]["seam"], 12)
        with patch.dict(CONFIG, clean_fraction=0.25, partitions=2):
            actual["base_windows"] = 16
            verify_joint(actual, budgets(rates))
            # Same number of each fix, but the two casing edits were separated.
            actual["joint"] = {"1:2:0": 3, "1:1:0": 2, "1:0:0": 7}
            with self.assertRaisesRegex(ValueError, "joint counts"):
                verify_joint(actual, budgets(rates))

    def test_duplicate_cannot_hide_an_omitted_original(self):
        part = ([], {}, {}, np.array([0, 0, 2]))
        with patch("shard_audit.inventory", return_value={"offsets": {"1": [0, 1, 2]}}):
            with self.assertRaisesRegex(ValueError, "one base row"):
                summarize([part, ([], {}, {}, np.array([]))])

    def test_detects_same_length_tampering_across_shard_boundary(self):
        rows = [b"1\n", b"2\n", b"3\n"]
        with tempfile.TemporaryDirectory() as tmp, patch.object(shards, "DIRECTORY", Path(tmp)), \
                patch.dict(shards.CONFIG, shard_rows=2):
            files = shards.write(rows, random.Random(3))
            self.assertEqual([s["rows"] for s in files], [2, 1])
            self.assertEqual(sorted(r for s in files for r in shards.read(s)), [1, 2, 3])
            path = Path(tmp) / (files[-1]["sha256"] + ".jsonl.gz")
            with path.open("r+b") as out:
                out.write(b"X")
            with self.assertRaisesRegex(ValueError, "Damaged"):
                list(shards.read(files[-1]))
