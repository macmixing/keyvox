"""Run via unittest discovery from the training directory."""
import random
import unittest

from calibration import Budget
from labels import apply
from measurement import measured
from synthesize import Generator


class LabelTests(unittest.TestCase):
    def setUp(self):
        self.generator = Generator(set(), random.Random(1))

    def test_paired_seam_split_uses_final_indices(self):
        clean = "ee ff, ll.\n\nMm!"
        request = Budget((("replace_with_comma", "seam", ".", True),))
        row = self.generator.sample(clean, request)
        self.assertEqual(row["boundary"], [(2, "replace_with_comma"), (3, "keep")])
        self.assertEqual(row["casing"][:3], ["keep", "keep", "lowercase"])
        self.assertEqual(measured(row, set()), request)
        self.assertNotIn("\n", row["text"])
        self.assertEqual(row["seams"], [2, 3])
        self.assertEqual(apply(row, set()), clean.replace("\n\n", " "))
        self.assertEqual(apply(row, set(), paragraph=True), clean)

    def test_raw_lowercase_seam_only_trains_gap(self):
        from labels import GAP, TERMINALS
        mark = sorted(TERMINALS)[0]
        budget = Budget(((next(iter(GAP)), "seam", mark, None),))
        text = " ".join(chr(i)*2 for i in range(97, 101)) + mark
        row = self.generator.sample(text, budget)
        self.assertEqual(measured(row, set()), budget)
        self.assertTrue(all(v == "keep" for v in row["casing"]))
        self.assertEqual(apply(row, set(), paragraph=True), text)

    def test_ellipsis_masks_the_following_word(self):
        clean = "gg ii… gg ii."
        row = self.generator.sample(clean, Budget())
        self.assertIsNone(row["casing"][2])
        self.assertEqual(apply(row, set()), clean)

    def test_mixed_case_is_kept_and_never_recased(self):
        row = self.generator.sample("Ff AbCd.", Budget())
        self.assertEqual(row["casing"][1], "keep")
        self.assertIsNone(self.generator.sample(row["text"], Budget(cases=("capitalized",))))
