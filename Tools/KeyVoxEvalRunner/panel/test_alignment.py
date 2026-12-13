import unittest

from alignment import anchors, number_readings, proposals, substitutions, words
from baseline import count, evidence


class AlignmentTests(unittest.TestCase):
    def test_ranges_preserve_contractions_and_skip_pure_insertions(self):
        heard = words("α β’γ δ ε ζ η θ")
        intended = words("Α β'γ δ ι κ λ μ η θ ν")
        self.assertEqual(anchors(heard, intended), [(0, 0), (1, 1), (2, 2), (5, 7), (6, 8)])
        self.assertEqual(list(substitutions(heard, intended)), [(3, 5, 3, 7)])
        self.assertEqual(list(substitutions(intended, heard)), [(3, 7, 3, 5)])

    def test_adjacent_numeric_rendering_keeps_lexical_offsets(self):
        token = str(10 ** 2 + 2)
        for reading in number_readings(token):
            heard = ["α", "β", token, "γ"]
            intended = ["δ", "ε", *reading, "ζ"]
            end = len(intended) - 1
            self.assertEqual(list(substitutions(heard, intended)), [(0, 2, 0, 2), (3, 4, end, end + 1)])
            self.assertEqual(list(substitutions(intended, heard)), [(0, 2, 0, 2), (end, end + 1, 3, 4)])
            self.assertEqual(list(substitutions(heard[:-1], intended[:-1])), [(0, 2, 0, 2)])
            self.assertEqual(list(substitutions([token], reading)), [])
            self.assertEqual(list(substitutions([token], [*reading, "ζ"])), [(0, 1, 0, len(reading) + 1)])

    def test_complete_spans_and_distinct_utterances(self):
        edits = []
        for before, after in [(1, 1), (1, 2), (2, 1), (2, 3), (2, 3)]:
            heard, target = " ".join(["α"] * before), " ".join(["β"] * after)
            row = dict(processedText=heard, paragraphsText=heard)
            edit, = proposals(row, target)
            record = evidence(dict(id="u", **edit))
            self.assertEqual((record["heard_count"], record["intended_count"]), (before, after))
            edits.append(record)
        totals = count(edits)
        self.assertEqual(totals["sound"], [5, 1])
        self.assertEqual(totals["2:3"], [2, 1])
        for group in ("one-one", "one-many", "many-one", "many-many"):
            self.assertIn(group, totals)

    def test_seam_uses_raw_offsets_after_normalization(self):
        row = dict(paragraphsText="α β.\n\nΓ! Δ… Ε... Ζ", processedText="β. Γ! Δ… Ε... Ζ")
        edits = list(proposals(row, "β, γ δ… ε... ζ"))
        self.assertEqual([e["action"] for e in sorted(edits, key=lambda e: e["index"])],
                         ["replace_with_comma", "lowercase", "remove", "lowercase"])
        self.assertEqual([e["location"] for e in edits if e["fix"] == "boundary"], ["seam", "in_chunk"])

    def test_split_inside_substitution_reaches_judgment(self):
        raw = "α β.\n\nΓ δ"
        edits = list(proposals(dict(processedText=raw, paragraphsText=raw), "α ε δ"))
        boundary, sound = edits
        self.assertEqual(boundary, dict(fix="boundary", index=2, target_range=[1, 2],
                                        location="seam", action="judge"))
        self.assertEqual((len(sound["heard"]), len(sound["intended"])), (2, 1))
