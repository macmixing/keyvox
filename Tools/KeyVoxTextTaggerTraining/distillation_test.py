"""Cross-check training tensors against the independent Phase 4 forward pass."""
import tempfile
import unittest
from pathlib import Path

import mlx.core as mx
import numpy as np
import sentencepiece
import torch

from batches import Alternatives, batch
from examples import LOCAL, RUN, TABLE, manifest, read_table
from joint import heads, objective
from reference import CONTEXT, WIDTH, checkpoint, encode, ordered
from student import forward, initialize
from piece_ranges import piece_ranges
from operating_point import choose
from sound_weights import balance


class DistillationTests(unittest.TestCase):
    def test_sound_weighting_shifts_positive_gradient_without_changing_mass(self):
        mass = np.array([90, 10])
        profiles = np.arange(2)[:, None]
        weights = balance(profiles, np.repeat(profiles, 50, axis=0), mass)
        np.testing.assert_allclose(weights * mass, [50, 50])
        labels = dict(labels=mx.array([[-1, -1]]), target=mx.ones((100,), dtype=mx.int32),
                      sound_weight=mx.array(np.repeat(weights, mass), dtype=mx.float32))
        def loss(scores):
            return objective([mx.zeros((1, 3)), mx.zeros((1, 4)), scores], labels)[0]
        gradient = np.array(mx.grad(loss)(mx.zeros((100, 2))))[:, 1]
        np.testing.assert_allclose(gradient[:90].sum(), gradient[90:].sum(), atol=1e-6)

    def test_four_repairs_per_harm_requires_joint_outcomes_on_both_engines(self):
        all_scores = (0, 1001)
        # The interaction at the lowest two thresholds adds a harmful
        # casing change on just one provider. A safer casing cutoff costs
        # less than raising the boundary cutoff. Both preserve four fixes.
        events = []
        for provider in range(2):
            for remove in ((0, 900), (900, 1001)):
                for case in ((0, 810), (810, 1001)):
                    harms = 1 + int(provider == 1 and not remove[0] and not case[0])
                    events.append((provider, (remove, all_scores, case), np.array([[4, 1], [4, harms]])))
        self.assertEqual(choose(events), dict(boundary_remove=0., boundary_comma=0.,
                                             casing=.81, sound_alike=1.))

    def test_no_safe_casing_repair_disables_casing(self):
        bounds = ((0, 1001), (0, 1001), (0, 1001))
        self.assertEqual(choose([(0, bounds, np.array([[4, 1], [0, 0]]))])["casing"], 1.)

    def test_leading_marker_and_fallback_bytes(self):
        processor = sentencepiece.SentencePieceProcessor(model_file=str(LOCAL/"english.model"))
        # Locate a learned letter piece that needs a separate dummy prefix.
        for i in range(processor.vocab_size()):
            text = processor.id_to_piece(i)
            if not text.isalpha():
                continue
            pieces = processor.encode(text, out_type="immutable_proto").pieces
            if len(pieces) > 1 and pieces[0].end == 0 and not processor.is_byte(pieces[0].id):
                break
        else:
            self.fail("Expected standalone dummy prefix")
        self.assertEqual(list(piece_ranges(processor, pieces, [(0, len(text), text)])), [(1, len(pieces)-1)])
        text = chr(0x10400)
        pieces = processor.encode(text, out_type="immutable_proto").pieces
        first = next(j for j, p in enumerate(pieces) if processor.is_byte(p.id))
        self.assertEqual(list(piece_ranges(processor, pieces, [(0, len(text), text)])), [(first, len(pieces)-1)])

    def test_long_window_and_span_logits(self):
        torch.set_num_threads(1)
        mx.random.seed(13)
        w = initialize(heads(WIDTH))
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "model.npz"
            mx.savez(str(path), **w)
            embedding, projection, blocks, norm, profile, matrices, margin = checkpoint(path)
        with np.load(RUN / (manifest()[0]["sha256"]+".npz")) as source:
            data = dict(source)
        offsets = data["offsets"]
        i = np.diff(offsets[:, 1]).argmax()
        a, b = offsets[i:i+2]
        ids = data["student"][a[1]:b[1]]
        self.assertGreater(len(ids), CONTEXT)
        data.update(soft_words=np.empty((len(data["words"]), 7)), soft_spans=np.empty((len(data["sound"]), 9)))
        inputs, words, sound = batch(data, i, i+1, Alternatives())
        boundary, casing, candidates = [np.array(v) for v in forward(w, inputs, mx.float32)]
        from reference import STRIDE
        last = len(ids)-CONTEXT
        hidden = {s: encode(ids[s:s+CONTEXT], embedding, projection, blocks, norm)
                  for s in [*range(0, last, STRIDE), last]}
        pooled = []
        for first, end in data["words"][words, 2:4]:
            start = max(hidden, key=lambda s: min(first-s, s+CONTEXT-1-end))
            pooled.append(hidden[start][[first-start, end-start]].mean(0))
        for matrix, actual in zip(matrices[:2], (boundary, casing)):
            expected = torch.stack([matrix @ torch.cat([h, profile]) for h in pooled])
            np.testing.assert_allclose(actual, expected.numpy(), atol=1e-4)
        processor = sentencepiece.SentencePieceProcessor(model_file=str(LOCAL/"english.model"))
        table = list(read_table(TABLE).items())
        self.assertTrue(any(b-a > 1 for a, b, _, _ in data["sound"][sound]))
        for actual, (a, b, index, _) in zip(candidates, data["sound"][sound], strict=True):
            heard, choices = table[index]
            query = matrices[2] @ torch.cat([ordered(pooled[a:b]), profile])
            for j, name in enumerate([heard, *choices]):
                vector = ordered([ordered(embedding[processor.encode(word)]) for word in name.split()], 0.75)
                expected = query @ vector / len(query)**0.5 + (0 if j else margin.item())
                self.assertAlmostEqual(actual[j], expected.item(), delta=1e-4)

    def test_distillation_masks_unlabeled_words(self):
        batch = dict(labels=mx.array([[-1, 0], [1, -1]]), target=mx.array([1]),
                     sound_weight=mx.ones((1,)), soft_words=mx.zeros((2, 7)), soft_spans=mx.zeros((1, 2)))
        scores = [mx.zeros((2, 3)), mx.zeros((2, 4)), mx.zeros((1, 2))]
        def gradient(values):
            return mx.grad(lambda s: objective(s, values)[0])(scores)
        base = gradient(batch)
        batch["soft_words"] = mx.arange(14).reshape(2, 7)
        batch["soft_spans"] = mx.arange(2).reshape(1, 2)
        changed = gradient(batch)
        for i, row in enumerate([1, 0, 0]):
            self.assertFalse(mx.allclose(base[i][row], changed[i][row]).item())
            if i < 2:
                self.assertTrue(mx.all(changed[i][1-row] == 0).item())
