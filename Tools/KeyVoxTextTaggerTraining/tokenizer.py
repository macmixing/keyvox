"""Train English Unigram and export its ID-ordered UTF-8 pieces and float32 scores."""
import io
import json
import struct

import sentencepiece as sp
from sentencepiece.sentencepiece_model_pb2 import ModelProto

from dataset import DATA, LOCAL, MANIFEST, OUTPUT, WINDOWS, check_inputs, digest, save
from inputs import excluded

SIZE = MANIFEST["vocabulary_size"]
Piece = ModelProto.SentencePiece


def train():
    buffer = io.BytesIO()
    with WINDOWS.open() as lines:
        sp.SentencePieceTrainer.train(
            sentence_iterator=(json.loads(line)["text"] for line in lines),
            model_writer=buffer, model_type="unigram", vocab_size=SIZE + 256,
            character_coverage=1.0, byte_fallback=True, normalization_rule_name="identity",
            remove_extra_whitespaces=False, shuffle_input_sentence=False, num_threads=1,
            max_sentence_length=16384, bos_id=-1, eos_id=-1)
    return ModelProto.FromString(buffer.getvalue())


def prune(model):
    # Reserve every alphabet symbol and byte. Drop the lowest scoring surplus
    # multi-character pieces after applying both English vocabulary filters.
    eligible = []
    blocked = []
    for i, entry in enumerate(model.pieces):
        if entry.type != Piece.NORMAL:
            continue
        if excluded(entry.piece.lstrip("▁")):
            blocked.append(i)
        elif len(entry.piece) > 1:
            eligible.append((entry.score, i))
    extra = len(model.pieces) - len(blocked) - SIZE
    if not 0 <= extra <= len(eligible):
        raise ValueError("Insufficient safe vocabulary")
    for index in sorted(blocked + [i for _, i in sorted(eligible)[:extra]], reverse=True):
        del model.pieces[index]
    model.trainer_spec.vocab_size = SIZE
    return len(blocked)


def export(model):
    data = bytearray(struct.pack("<4sI", b"KVU1", len(model.pieces)))
    for entry in model.pieces:
        piece = entry.piece.encode()
        data.extend(struct.pack("<BBf", entry.type, len(piece), entry.score))
        data.extend(piece)
    return data


def main():
    check_inputs()
    model = train()
    removed = prune(model)
    binary = model.SerializeToString()
    processor = sp.SentencePieceProcessor(model_proto=binary)
    if processor.vocab_size() != SIZE:
        raise ValueError("Wrong vocabulary size")
    path = OUTPUT / "tokenizer.bin"
    path.write_bytes(export(model))
    local = LOCAL / "english.model"
    local.write_bytes(binary)
    save(DATA / "tokenizer.json", {"sentencepiece": sp.__version__, "excluded": removed,
                                  "model_sha256": digest(local), "table_sha256": digest(path)})


if __name__ == "__main__":
    main()
