"""Conflicting inputs must keep the clean row and the original edit mix."""
import io
import json
import random
import unittest

from calibration import Budget
from labels import apply
from measurement import measured
from unittest.mock import Mock
from synthesize import Generator
from unique_inputs import conflicts, clean, fingerprint, resolve


class UniqueInputTests(unittest.TestCase):
    def test_clean_input_wins_across_shards_regardless_of_seam_metadata(self):
        rows = [{"text": "Aa. Bb.", "seams": seams} for seams in ([1], [])]
        dirty, original = (fingerprint(r) for r in rows)
        for groups, index in (([[(dirty, False)], [(original, True)]], 0),
                              ([[(original, True)], [(dirty, False)]], 1)):
            occupied, replace = conflicts(groups)
            self.assertEqual(replace, {index: [0]})
            self.assertEqual(len(occupied), 1)

    def test_forced_substitution_moves_without_changing_clean_coverage(self):
        table = {"aa": ["bb"]}
        gen = Generator(table, set(), {"aa": 1}, random.Random(3))
        texts = ["bb.", "cc bb."]
        request = Budget(sounds=((1, 1),))
        rows = [dict(offset=i, **gen.sample(t, b)) for i, (t, b) in
                enumerate(zip(texts, [request, Budget()]))]
        corpus = io.BytesIO(json.dumps({"text": texts[0]}).encode())
        occupied = set(map(fingerprint, rows))
        resolve(rows, [0], occupied, gen, Mock(), corpus)
        self.assertTrue(clean(rows[0]))
        self.assertEqual(measured(rows[1], set()), request)
        self.assertEqual([apply(r, set(), table) for r in rows], texts)
        self.assertEqual(len({r["text"] for r in rows} | {"aa."}), 3)
