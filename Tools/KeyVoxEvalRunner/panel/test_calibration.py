import json
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

from baseline import summary
from panel import PROVIDERS, manifest
from sampling import verify_draw


class CalibrationTests(unittest.TestCase):
    def test_rates_include_clean_clips_and_exclude_targeted_shapes(self):
        clips = {uid: dict(selection="random", gold_text="α β", source="a", speaker=uid)
                 for uid in "abc"}
        clips["d"] = dict(selection="targeted", gold_text="α")
        first, second = PROVIDERS
        errors = [dict(provider=first, fix="casing", id="a")] * 2
        errors.append(dict(provider=second, fix="sound", id="d", heard=["α"], intended=["β", "γ"]))
        result = summary(clips, errors)
        sample = result["random"]
        self.assertEqual((sample["utterances"], sample["words"]), (3, 6))
        rates = sample["providers"][first]["casing"]
        self.assertAlmostEqual(rates["affected_percent"]["rate"], 100 / 3)
        self.assertAlmostEqual(rates["per_1000_words"]["rate"], 2000 / 6)
        self.assertEqual(sample["providers"][second]["sound"]["per_1000_words"]["rate"], 0)
        shapes = result["targeted"]["providers"]
        self.assertEqual(shapes[first], {})
        self.assertEqual(shapes[second]["1:2"], [1, 1])

    def test_margin_accounts_for_repeated_speakers(self):
        clips = {i: dict(selection="random", gold_text="α", source="a", speaker=i // 2)
                 for i in range(4)}
        provider = PROVIDERS[0]
        errors = [dict(provider=provider, fix="boundary", id=i) for i in (0, 1)]
        def margin():
            return summary(clips, errors)["random"]["providers"][provider]["boundary"]["affected_percent"]["margin95"]
        self.assertAlmostEqual(margin(), 1.96 * 50)
        for clip in clips.values():
            clip["speaker"] = None
        self.assertAlmostEqual(margin(), 1.96 * 50 / 3 ** 0.5)

    def test_manifest_rejects_missing_selection_or_inconsistent_rank(self):
        with TemporaryDirectory() as tmp:
            file = Path(tmp) / "clips"
            clip = dict(id="a", split="dev", speaker=None, source="fleurs", origin="u", sha256="h")
            for change in [{}, dict(selection="random"), dict(selection="targeted", rank="1"),
                           dict(selection="heldout")]:
                file.write_text(json.dumps(clip | change))
                with self.assertRaises(ValueError):
                    manifest(file)

    def test_draw_replay_rejects_substitution_and_reranking(self):
        frame = [("a", "", ""), ("b", "", "")]
        design = dict(seed="0", eligible=2, draw=1)
        row = dict(selection="random", rank="1", origin="a", start="", end="")
        verify_draw("s", frame, [row], design)
        for change in [dict(origin="b"), dict(rank="2"), dict(selection="targeted")]:
            with self.assertRaises(ValueError):
                verify_draw("s", frame, [row | change], design)
