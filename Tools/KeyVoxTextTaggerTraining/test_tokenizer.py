"""Compare the installed runtime table with the local training model."""
import json
import struct
import unittest

import sentencepiece as sp

from tokenizer import DATA, LOCAL, OUTPUT, SIZE, Piece, digest, excluded


class TokenizerTests(unittest.TestCase):
    def test_runtime_table_preserves_all_ids_scores_and_types(self):
        model = LOCAL / "english.model"
        path = OUTPUT / "tokenizer.bin"
        manifest = json.loads((DATA / "tokenizer.json").read_text())
        self.assertEqual(digest(model), manifest["model_sha256"])
        self.assertEqual(digest(path), manifest["table_sha256"])
        processor = sp.SentencePieceProcessor(model_file=str(model))
        with path.open("rb") as stream:
            self.assertEqual(struct.unpack("<4sI", stream.read(8)), (b"KVU1", SIZE))
            for i in range(SIZE):
                kind, length, score = struct.unpack("<BBf", stream.read(6))
                piece = stream.read(length).decode()
                self.assertEqual((piece, score), (processor.id_to_piece(i), processor.get_score(i)))
                expected = Piece.UNKNOWN if processor.is_unknown(i) else (
                    Piece.BYTE if processor.is_byte(i) else Piece.NORMAL)
                self.assertEqual(kind, expected)
                if kind == Piece.NORMAL:
                    self.assertFalse(excluded(piece.lstrip("▁")))
            self.assertFalse(stream.read(1))

    def test_preserves_case_whitespace_and_unseen_unicode(self):
        processor = sp.SentencePieceProcessor(model_file=str(LOCAL / "english.model"))
        text = "ÀbC aBc\n\n🔬\U0010fffd"
        self.assertNotEqual(processor.encode(text), processor.encode(text.lower()))
        ids = processor.encode(text)
        self.assertNotIn(processor.unk_id(), ids)
        self.assertEqual(processor.decode(ids), text)
