from pathlib import Path
import re
import sys
import unittest

TOOLS = Path(__file__).resolve().parents[2]
sys.path[:0] = [str(TOOLS / "Pronunciation"), str(TOOLS / "KeyVoxTypingModels")]

from built_words import BuiltWords


class BuiltWordsTests(unittest.TestCase):
    """The terms are made up of harmless words."""

    def setUp(self):
        spellings = ["lampy", "lampier", "lampish", "lamped", "lamping", "crated", "crating", "crate",
                     "crat", "cratish", "lamphouse", "house", "Lamper", "crathouse"]
        self.words = BuiltWords({"lamp", "crat"}.__contains__, re.compile("lamp"), spellings)

    def test_words_built_on_a_term(self):
        for word in ("lampy", "lampier", "lampish", "lamped", "lamping"):
            self.assertTrue(self.words.contains(word), word)

    def test_word_built_on_another_word_stays(self):
        for word in ("crated", "crating", "cratish"):
            self.assertFalse(self.words.contains(word), word)

    def test_name_stays(self):
        self.assertFalse(self.words.contains("lamper"))

    def test_only_the_severest_terms_join_other_words(self):
        self.assertTrue(self.words.contains("lamphouse"))
        self.assertFalse(self.words.contains("crathouse"))


if __name__ == "__main__":
    unittest.main()
