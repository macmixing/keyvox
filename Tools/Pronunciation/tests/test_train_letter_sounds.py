from pathlib import Path
import re
import sys
import unittest


sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import train_letter_sounds as training


# The phonemes of each letter.
ALIGNED = {
    "cat": [("K",), ("AE",), ("T",)], "cab": [("K",), ("AE",), ("B",)], "cot": [("K",), ("AA",), ("T",)],
    "cent": [("S",), ("EH",), ("N",), ("T",)], "cell": [("S",), ("EH",), ("L",), ()],
}
WORDS = {word: tuple(phoneme for sound in sounds for phoneme in sound) for word, sounds in ALIGNED.items()}
NOTHING = re.compile(r"(?!)")


class LetterSoundTrainingTests(unittest.TestCase):
    def test_wider_rules_hold_what_narrower_ones_get_wrong(self):
        rules = training.rules_from(ALIGNED, NOTHING)
        self.assertEqual(rules["c"], ("K",))
        self.assertEqual(rules["ce"], ("S",))
        self.assertNotIn("ca", rules)
        self.assertEqual(training.pronounce("cent", rules), WORDS["cent"])

    def test_word_order_and_process_count_do_not_change_the_rules(self):
        rules = training.rules_from(training.alignments(WORDS, 1), NOTHING)
        reordered = dict(reversed(WORDS.items()))
        self.assertEqual(training.rules_from(training.alignments(reordered, 3), NOTHING), rules)

    def test_rows_that_match_the_exclusions_are_left_out(self):
        self.assertNotIn("ce", training.rules_from(ALIGNED, re.compile("ce")))

    def test_rows_that_spell_a_hashed_word_are_left_out(self):
        self.assertNotIn("ce", training.rules_from(ALIGNED, NOTHING, frozenset([training.word_hash("ce")])))


if __name__ == "__main__":
    unittest.main()
