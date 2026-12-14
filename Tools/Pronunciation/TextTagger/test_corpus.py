"""Exercise the corpus filters and word splitting shared by every tagger build stage."""
import unittest
from unittest.mock import patch

from supplements import clean_turn
from corpus import contains_code
from leakage import ReferenceIndex
from lexicon import dictionary
from phrases import spans


class CorpusTests(unittest.TestCase):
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

    def test_edge_apostrophes_belong_only_to_registered_unquoted_forms(self):
        with patch("lexicon.excluded", return_value=False):
            lex = dictionary(["a AH0", "'b B", "c' K", "b B", "c K"])
        self.assertEqual([w for _, _, w in spans("a ’b c’", lex)], ["a", "'b", "c'"])
        self.assertEqual([w for _, _, w in spans("a 'b c' a", lex)], ["a", "b", "c", "a"])

    def test_unfenced_statement_before_whitespace_collapse(self):
        self.assertTrue(contains_code("A b.\nf (42)\nC d."))
        self.assertFalse(contains_code("A b (42) c."))

    def test_overlap_away_from_edges_and_short_references(self):
        ref = tuple("abcdefghijkl")
        blocked = ReferenceIndex([" ".join(ref), " ".join(ref[:4])])
        self.assertTrue(blocked.overlaps(("z", *ref[3:11], "z")))
        self.assertTrue(blocked.overlaps(("z", *ref[:4], "z")))
        self.assertFalse(blocked.overlaps(ref[3:10]))
