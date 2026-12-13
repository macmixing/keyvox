"""Exercise actual joins, rule transfer and the data boundaries around them."""
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import artifacts
from audit import classify
from budget import SEARCH_FLOOR, compact, search_inventory
from corpus import contains_code
from supplements import clean_turn
from evaluation import coverage
from groups import LIMIT, groups, retain
from leakage import ReferenceIndex
from lexicon import dictionary
from phones import normalized, supported
from rules import learn
from similarity import close
from pronunciations import predict, preferred, spell, supplement, usable
from phrases import frequent, runs
from verify import verify_table


class GroupTests(unittest.TestCase):
    def test_measurement_rejects_mixed_builds_and_preserves_reserved_result(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(artifacts, "WORK", Path(tmp)), \
                patch.object(artifacts, "OUTPUT", Path(tmp)):
            root = Path(tmp)
            for name in ("ranked.tsv", "counts.json", "windows.jsonl", "lexicon.tsv", "oov.txt",
                         "supplement.tsv", "english.fst", "sound-alike-groups-en.tsv"):
                (root / name).write_text(name)
            checksum = artifacts.digest(root / "sound-alike-groups-en.tsv")
            (root / "tagger_config.json").write_text(json.dumps({"sound_alike_sha256": {"en": checksum}}))
            artifacts.record_build()
            self.assertEqual(artifacts.check_build(), checksum)
            path = artifacts.report_path(checksum, True)
            path.write_text("1")
            with self.assertRaises(FileExistsError):
                artifacts.report_path(checksum, True)
            self.assertEqual(path.read_text(), "1")
            (root / "ranked.tsv").write_text("2")
            with self.assertRaises(ValueError):
                artifacts.check_build()

    def test_generated_consonant_cluster_uses_attested_letter_names(self):
        names = {"b": ("B", "IY1"), "d": ("D", "IY1")}
        self.assertEqual(preferred("bd", {("B", "D")}, {}, names), {names["b"] + names["d"]})
        original = {("B", "AE1", "D"), ("B", "AH0", "D")}
        self.assertEqual(preferred("bád", {("B", "D")}, {"bad": original}, names), original)

    def test_surface_check_keeps_accented_words_and_rejects_styled_letters(self):
        lex = {"bád": {("B", "AE", "D")}, "bd": {("B", "D")}}
        self.assertTrue(usable("Bád", lex, set(lex)))
        self.assertFalse(usable("Bád 𝒷", lex, set(lex)))
        self.assertFalse(usable("Á", lex, set(lex)))
        self.assertFalse(usable("bd", lex, set(lex)))

    def test_mapped_selection_prioritizes_phone_evidence_over_lexical_order(self):
        rows = {"a": ["b", "c", "d"]}
        counts = {w: 32 for w in "abcd"}
        evidence = {"a": {"b": 7, "c": 3, "d": 0}}
        self.assertEqual(compact(rows, counts, limit=4, penalties=evidence), {"a": ["d"]})

    def test_rare_long_spans_cannot_displace_higher_utility_pairs(self):
        short = "a b"
        long = "a " * 40 + "b"
        counts = {short: 32768, long: 2, "c": 32768}
        self.assertEqual(search_inventory(counts), {short: 32768, "c": 32768})
        rows = {short: ["c"], long: ["c"]}
        self.assertEqual(compact(rows, counts, 6, SEARCH_FLOOR), {short: ["c"]})
        with self.assertRaises(ValueError):
            compact(rows, counts, 12, SEARCH_FLOOR)

    def test_long_chat_turns_still_require_case_punctuation_and_clear_flags(self):
        text = "A " + "b " * 180 + "c.\nD e."
        turn = dict(language="English", redacted=False, toxic=False, content=text)
        for role in ("assistant", "user"):
            self.assertEqual(clean_turn(dict(turn, role=role)), text)
        turn["role"] = "assistant"
        for change in (dict(redacted=True), dict(toxic=None), dict(content=text.lower()),
                       dict(content=text[:-1]), dict(content=text + "!")):
            self.assertIsNone(clean_turn(turn | change))

    def test_chat_sentences_require_case_and_punctuation_before_windowing(self):
        turn = dict(role="user", language="English", redacted=False, toxic=False)
        for text in ("Abcdefg. abc.", "A b,. C.", "A ‘b.\n" + "C d. " * 7 + "E f’."):
            self.assertIsNone(clean_turn(turn | dict(content=text)))

    def test_silent_prediction_retries_only_failed_inputs_and_keeps_best_nonempty(self):
        with patch("pronunciations.excluded", return_value=False), \
                patch("lexicon.excluded", return_value=False), \
                patch("pronunciations.subprocess.check_output",
                      side_effect=["a\tEY1\nb\t\n", "b\t\nb\tB\nb\tB IY1\n"]) as run:
            self.assertEqual(predict({"a", "b"}), {"a": {("EY1",)}, "b": {("B",)}})
            self.assertEqual(run.call_count, 2)

    def test_budget_charges_shared_key_once_and_counts_multibyte_text(self):
        rows = {"é": ["a b", "c"], "d": ["e"]}
        counts = {"é": 64, "a b": 64, "c": 32, "d": 2, "e": 2}
        size = len("é\ta b\tc\n".encode())
        self.assertEqual(compact(rows, counts, size), {"é": ["a b", "c"]})
        self.assertEqual(compact(rows, counts, size - 1), {"é": ["a b"]})

    def test_singletons_get_predictions_before_phrase_counting(self):
        ordinary = {("K", "AE1", "D")}
        names = {"c": ("S", "IY1"), "d": ("D", "IY1")}
        with patch("pronunciations.excluded", return_value=False), \
                patch("pronunciations.predict", return_value={"cd": ordinary}) as predict:
            extra = supplement({"Cd", "CD"}, {}, set(), names)
        predict.assert_called_once_with({"cd"})
        self.assertEqual(extra["cd"], ordinary)
        self.assertEqual(extra["CD"], {names["c"] + names["d"]})

    def test_repeated_voicing_transfers_to_a_new_edge_and_word_count(self):
        lex = {"a": [("P", "IY")], "b": [("B", "IY")], "c": [("T", "UW")],
               "d": [("D", "UW")], "e": [("IH",)], "f": [("K",)], "g": [("IH", "G")]}
        rows = [{"heard": [a], "intended": [b]} for a, b in (("a", "b"), ("c", "d"))]
        self.assertEqual(groups({"e f": 4, "g": 5}, lex, learn(rows, lex)), {"e f": ["g"]})

    def test_variants_resegment_without_losing_case_or_contractions(self):
        with patch("lexicon.excluded", return_value=False):
            raw = dictionary(["a'b K AE1", "a'b(2) T AO0 P # alternate", "c T", "d AA1 P",
                              "e T AA0", "f P"])
        lex = {k: normalized(v) for k, v in raw.items()}
        result = groups({"A'b": 4, "c d": 5, "E f": 6}, lex, {})
        self.assertEqual(result["A'b"], ["E f", "c d"])
        self.assertEqual(result["c d"], ["E f", "A'b"])
        self.assertEqual(result["E f"], ["c d", "A'b"])

    def test_initialism_needs_dictionary_evidence_even_in_a_phrase(self):
        self.assertFalse(supported(["Ab", "CD"], {"cd"}, {}))
        self.assertTrue(supported(["Ab", "CD"], {"ab"}, {}))

        letters = {"c": ("S", "IY1"), "d": ("D", "IY1")}
        self.assertEqual(spell("CD", letters), {("S", "IY1", "D", "IY1")})
        self.assertFalse(spell("Cd", letters))

    def test_multiple_phone_reduction_transfers_across_changed_boundaries(self):
        lex = {"a": [("T", "AH")], "b": [("S",)], "c": [("T", "Z")],
               "d": [("K",)], "e": [("ER", "S")], "f": [("K", "Z")]}
        rules = learn([{"heard": ["a", "b"], "intended": ["c"]}], lex)
        self.assertEqual(groups({"d e": 5, "f": 3}, lex, rules), {"d e": ["f"]})

    def test_separated_elisions_copy_the_whole_intervening_run(self):
        lex = {"a": [("T", "V")], "b": [("M", "AE", "K", "D")],
               "c": [("T", "M")], "d": [("AE", "K")],
               "e": [("R", "F")], "f": [("N", "UW", "P", "L", "T")],
               "g": [("R", "N", "UW")], "h": [("P", "L")], "i": [("P", "S")]}
        rules = learn([{"heard": ["a", "b"], "intended": ["c", "d"]}], lex)
        result = groups({"e f": 4, "g h": 4, "g i": 3}, lex, rules)
        self.assertEqual(result, {"e f": ["g h"]})

    def test_only_observed_direction_transfers_to_a_new_phone_pair(self):
        lex = {"a": [("P", "IY")], "b": [("B", "IY")], "c": [("K", "AE")],
               "d": [("G", "AE")], "e": [("G", "EH")]}
        learned = learn([{"heard": ["a"], "intended": ["b"]}], lex)
        self.assertEqual(groups({"c": 3, "d": 4, "e": 5}, lex, learned), {"c": ["d"]})

    def test_contraction_evidence_does_not_allow_general_deletion(self):
        lex = {"a": [("T", "AH")], "b": [("S",)], "c'd": [("T", "S")],
               "e": [("T", "S")]}
        rules = learn([{"heard": ["a", "b"], "intended": ["c'd"]}], lex)
        self.assertEqual(groups({"a b": 5, "c'd": 4, "e": 6}, lex, rules)["a b"], ["c'd"])

    def test_exact_match_survives_cap_and_multiple_variants(self):
        spans = {chr(97 + i): i + 1 for i in range(LIMIT + 3)}
        lex = {s: [("T", "IY", "S")] for s in spans}
        lex["a"] = [("T", "IY"), ("T", "IY", "S")]
        lex["b"] = [("T", "IY")]
        rules = learn([{"heard": ["b"], "intended": ["c"]}], lex)
        targets = groups(spans, lex, rules)["b"]
        self.assertEqual(targets, ["a", *list(reversed(spans))[:LIMIT - 1]])

    def test_edge_apostrophes_belong_only_to_registered_unquoted_forms(self):
        with patch("lexicon.excluded", return_value=False):
            lex = dictionary(["a AH0", "'b B", "c' K", "b B", "c K"])
        self.assertEqual(list(runs("a ’b c’", lex)), [("a", "'b", "c'")])
        self.assertEqual(list(runs("a 'b c' a", lex)), [("a",), ("b", "c"), ("a",)])

    def test_unfenced_statement_before_whitespace_collapse(self):
        self.assertTrue(contains_code("A b.\nf (42)\nC d."))
        self.assertFalse(contains_code("A b (42) c."))

    def test_frequent_near_match_survives_rare_exact_variants(self):
        choices = {chr(97 + i): (0, 0) for i in range(LIMIT)}
        counts = {s: 2 for s in choices}
        choices["z"] = (60, -2)
        counts["z"] = 256
        selected = retain("x", choices, counts)
        self.assertEqual(choices[selected[0]], (0, 0))
        self.assertIn("z", selected)
        self.assertEqual(len(selected), LIMIT)

    def test_floor_punctuation_and_unknown_tokens_break_runs(self):
        seq = list(runs("A’b c d, A'b c d 1 A'b c e", {"a'b", "c", "d", "e"}))
        spans = dict(frequent(seq, floor=2))
        self.assertEqual(spans["A'b", "c", "d"], 2)
        self.assertNotIn(("d", "A'b"), spans)
        self.assertNotIn(("c", "e"), spans)

    def test_overlap_away_from_edges_and_short_references(self):
        ref = tuple("abcdefghijkl")
        blocked = ReferenceIndex([" ".join(ref), " ".join(ref[:4])])
        self.assertTrue(blocked.overlaps(("z", *ref[3:11], "z")))
        self.assertTrue(blocked.overlaps(("z", *ref[:4], "z")))
        self.assertFalse(blocked.overlaps(ref[3:10]))

    def test_audit_can_reject_an_admissible_weak_phone_change(self):
        left, right = ("AH", "T"), ("IH", "D")
        self.assertTrue(close(left, right))
        self.assertEqual(classify({left}, {right}), "outside")
        self.assertEqual(classify({left}, set()), "unknown")

    def test_complete_sequence_and_missing_keys_in_denominator(self):
        rows = [dict(id=i, heard=[h], intended=["B", "c"], heard_count=1, intended_count=2)
                for i, h in enumerate("abcd")]
        report = coverage(rows, {"a": ["B"], "b": ["b c"], "c": ["B c"]})
        self.assertEqual(list(report.values()), [{"hits": 1, "errors": 4, "clips": 4}])

    def test_reject_modified_table(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp)
            (path / "tagger_config.json").write_text(json.dumps({"sound_alike_sha256": {"en": "0" * 64}}))
            (path / "sound-alike-groups-en.tsv").write_text("a\tb\n")
            with self.assertRaises(ValueError):
                verify_table(path)
