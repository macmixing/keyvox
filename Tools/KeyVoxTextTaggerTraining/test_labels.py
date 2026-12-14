"""Run via unittest discovery from the training directory."""
import random
import unittest

from calibration import Budget, calibrate
from labels import apply
from measurement import measured, shifted
from synthesize import Generator


class LabelTests(unittest.TestCase):
    def setUp(self):
        self.table = {"aa bb": ["cc"], "dd": ["ee ff"], "gg": ["hh"],
                      "gg ii": ["jj"], "ii": ["kk"]}
        self.generator = Generator(self.table, set(), dict.fromkeys(self.table, 1), random.Random(1))

    def test_expansion_contraction_and_seam_use_final_indices(self):
        clean = "cc ee ff, ll.\n\nMm!"
        request = Budget((("replace_with_comma", "seam", ".", True),), (), ((2, 1), (1, 2)))
        row = self.generator.sample(clean, request)
        self.assertEqual(row["sound"], [[0, 2, "cc"], [2, 3, "ee ff"]])
        self.assertEqual(row["boundary"], [(3, "replace_with_comma"), (4, "keep")])
        self.assertEqual(row["casing"][:4], [None, None, None, "lowercase"])
        self.assertEqual(measured(row, set()), request)
        self.assertTrue(shifted(row))
        self.assertNotIn("\n", row["text"])
        self.assertEqual(row["seams"], [3, 4])
        self.assertEqual(apply(row, set(), self.table), clean.replace("\n\n", " "))
        self.assertEqual(apply(row, set(), self.table, paragraph=True), clean)
        with self.assertRaises(ValueError):
            apply(row, set(), {"aa bb": ["cc"], "dd": ["ee"]})

    def test_raw_lowercase_seam_only_trains_gap(self):
        from labels import GAP, TERMINALS
        mark = sorted(TERMINALS)[0]
        budget = Budget(((next(iter(GAP)), "seam", mark, None),))
        text = " ".join(chr(i)*2 for i in range(97, 101)) + mark
        row = self.generator.sample(text, budget)
        self.assertEqual(measured(row, set()), budget)
        self.assertTrue(all(v == "keep" for v in row["casing"]))
        self.assertEqual(apply(row, set(), self.table, paragraph=True), text)

    def test_overlap_negatives_and_ellipsis(self):
        clean = "gg ii… gg ii."
        row = self.generator.sample(clean, Budget())
        self.assertEqual(row["keep_original"], [[0, 1], [0, 2], [1, 2], [3, 4]])
        self.assertIsNone(row["casing"][2])
        self.assertEqual(apply(row, set(), self.table), clean)

    def test_mixed_case_keeps_both_negative_labels(self):
        table = {"AbCd": ["ee"]}
        generator = Generator(table, set(), {"AbCd": 1}, random.Random(1))
        row = generator.sample("Ff AbCd.", Budget())
        self.assertEqual(row["casing"][1], "keep")
        self.assertEqual(row["keep_original"], [[1, 2]])
        self.assertIsNone(generator.sample(row["text"], Budget(cases=("capitalized",))))

    def test_random_only_pair_retains_measured_rate(self):
        def error(index, count):
            return dict(provider=0, id=index, fix="sound", heard_count=count, intended_count=1)
        rates = [error(0, 1), error(1, 4)]
        support = {(1, 1): 100, (4, 1): 10}
        result, extra = calibrate(rates, rates[:1], random.Random(1), support, repetitions=3)
        self.assertFalse(extra)
        for pair in support:
            self.assertEqual(sum(b.sounds.count(pair) for b in result), 3)

    def test_rejects_punctuation_breaks_and_wrong_case(self):
        for text in ("ee, ff.", "ee.\n\nff.", "Ee ff."):
            self.assertIsNone(self.generator.sample(text, Budget(sounds=((1, 2),))))
