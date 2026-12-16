"""The labels real dictation gets from its human reference."""
import unittest

import dataset  # Puts the sibling tools on the import path.
from capital_labels import stray_capitals
from dictation_examples import initial_capital
from runtime_candidates import sentence_period
from mark_labels import LONGEST_MISMATCH, mark_actions
from phrases import spans


class MarkLabelTests(unittest.TestCase):
    heard = "We talked about the plan. And then we left"

    def action(self, reference, **options):
        return mark_actions(self.heard, reference, [5], **options)[5]

    def test_a_period_inside_a_clause_is_removed(self):
        self.assertEqual(self.action("We talked about the plan and then we left."), "remove")
        self.assertEqual(self.action("We talked about the plan, and then we left."), "replace_with_comma")

    def test_a_period_between_clauses_is_kept(self):
        for mark in (".", "?", ";", ":", " –", " -", ")", "\""):
            with self.subTest(mark=mark):
                self.assertEqual(self.action(f"We talked about the plan{mark} and then we left."), "keep")

    def test_a_clause_end_near_misheard_words_keeps_the_mark(self):
        self.assertEqual(self.action("We talked about the planet. Then we left."), "keep")

    def test_a_reference_without_the_words_around_the_mark_says_nothing(self):
        self.assertIsNone(self.action(" ".join(["else"] * (LONGEST_MISMATCH + 2))))

    def test_a_capital_that_only_opens_a_sentence_keeps_the_mark(self):
        reference = "We talked about the plan And then we left"
        self.assertEqual(self.action(reference, opens_sentence=lambda word: True), "keep")
        self.assertEqual(self.action(reference, opens_sentence=lambda word: False), "remove")


class SentencePeriodTests(unittest.TestCase):
    def periods(self, text):
        parts = list(spans(text, set()))
        return [i for i in range(1, len(parts)) if sentence_period(text, parts, i)]

    def test_initials_and_titles_without_vowels_do_not_end_a_sentence(self):
        self.assertEqual(self.periods("Ask J. Doe or Dr. Doe"), [])
        self.assertEqual(self.periods("Ask them. Or wait"), [2])

    def test_only_periods_count(self):
        self.assertEqual(self.periods("Is it? Yes! Fine, then"), [])


class NextWordTests(unittest.TestCase):
    def test_a_word_of_any_length_with_only_a_first_capital_can_be_lowered_after_a_period(self):
        for word, lowered in (("A", True), ("And", True), ("a", False), ("AND", False), ("McCoy", False)):
            with self.subTest(word=word):
                self.assertEqual(initial_capital(word), lowered)


class CapitalLabelTests(unittest.TestCase):
    heard = "We saw The team"

    def test_the_reference_decides_the_capital_of_the_same_word(self):
        self.assertEqual(stray_capitals(self.heard, "We saw the team.", [2]), {2: (True, True)})
        self.assertEqual(stray_capitals(self.heard, "We saw The team.", [2]), {2: (False, True)})

    def test_a_misheard_capital_is_stray_only_in_place_of_lowercase_words(self):
        self.assertEqual(stray_capitals(self.heard, "We saw a team.", [2]), {2: (True, False)})
        self.assertEqual(stray_capitals(self.heard, "We saw Paris team.", [2]), {2: (False, False)})

    def test_an_added_capital_is_stray_only_inside_a_clause(self):
        self.assertEqual(stray_capitals(self.heard, "We saw team.", [2]), {2: (True, False)})
        self.assertEqual(stray_capitals(self.heard, "We saw. Team", [2]), {2: (False, False)})


if __name__ == "__main__":
    unittest.main()
