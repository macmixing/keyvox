"""Cross-check training tensors against the independent Phase 4 forward pass."""
import tempfile
import unittest
from pathlib import Path

import mlx.core as mx
import numpy as np
import sentencepiece
import torch

from batches import batch
from examples import LOCAL, RUN, manifest
from joint import heads, objective
from reference import CONTEXT, STRIDE, WIDTH, encode
from student import forward, initialize
from trained_heads import checkpoint
from piece_ranges import piece_ranges
from operating_point import choose


class DistillationTests(unittest.TestCase):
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
        self.assertEqual(choose(events), dict(boundary_remove=0., boundary_comma=0., casing=.81))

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

    def test_long_window_logits(self):
        torch.set_num_threads(1)
        mx.random.seed(13)
        w = initialize(heads(WIDTH))
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "model.npz"
            mx.savez(str(path), **w)
            embedding, projection, blocks, norm, profile, matrices = checkpoint(path)
        with np.load(RUN / (manifest()[0]["sha256"]+".npz")) as source:
            data = dict(source)
        offsets = data["offsets"]
        i = np.diff(offsets[:, 1]).argmax()
        a, b = offsets[i:i+2]
        ids = data["student"][a[1]:b[1]]
        self.assertGreater(len(ids), CONTEXT)
        data.update(soft_words=np.empty((len(data["words"]), 7)))
        inputs, words = batch(data, i, i+1)
        boundary, casing = [np.array(v) for v in forward(w, inputs, mx.float32)]
        last = len(ids)-CONTEXT
        hidden = {s: encode(ids[s:s+CONTEXT], embedding, projection, blocks, norm)
                  for s in [*range(0, last, STRIDE), last]}
        pooled = []
        for first, end in data["words"][words, 2:4]:
            start = max(hidden, key=lambda s: min(first-s, s+CONTEXT-1-end))
            pooled.append(hidden[start][[first-start, end-start]].mean(0))
        for matrix, actual in zip(matrices, (boundary, casing), strict=True):
            expected = torch.stack([matrix @ torch.cat([h, profile]) for h in pooled])
            np.testing.assert_allclose(actual, expected.numpy(), atol=1e-4)

    def test_distillation_masks_unlabeled_words(self):
        batch = dict(labels=mx.array([[-1, 0], [1, -1]]), soft_words=mx.zeros((2, 7)))
        scores = [mx.zeros((2, 3)), mx.zeros((2, 4))]
        def gradient(values):
            return mx.grad(lambda s: objective(s, values)[0])(scores)
        base = gradient(batch)
        batch["soft_words"] = mx.arange(14).reshape(2, 7)
        changed = gradient(batch)
        for i, row in enumerate([1, 0]):
            self.assertFalse(mx.allclose(base[i][row], changed[i][row]).item())
            self.assertTrue(mx.all(changed[i][1-row] == 0).item())
