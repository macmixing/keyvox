"""Generate an isolated English verification directory. No app bundle is modified."""
import argparse
import json
from pathlib import Path

import sentencepiece
import torch

from index_table import LOCAL, digest, prepare
from dataset import WINDOWS
from phrases import spans
from reference import CONTEXT, attention_fixture, checkpoint, export, predict
from labels import before, labelable, TERMINALS

ENGINES = ("whisper", "parakeet")


def sample(processor, edges):
    with WINDOWS.open() as lines:
        for line in lines:
            text = json.loads(line)["text"]
            parts = list(spans(text, edges))
            if len(parts) != 40 or len(processor.encode(text)) != 60:
                continue
            boundaries = [i for i in range(1, len(parts)) if before(text, parts, i).strip() in TERMINALS]
            if not boundaries or not all(labelable(text, parts, i) for i in range(len(parts))):
                continue
            return text, parts, boundaries
    raise ValueError("No qualifying benchmark window")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--checkpoint", type=Path)
    parser.add_argument("--thresholds", type=Path,
                        help="Tuned English cutoffs JSON: per-engine join (tagger, redecode) and lowercase")
    args = parser.parse_args()
    directory = args.directory
    directory.mkdir(exist_ok=True, parents=True)
    torch.set_num_threads(1)
    edges, config = prepare(directory)
    path = directory / "tagger-v1.kvdt"
    with (directory / "gemm.bin").open("wb") as checks:
        model = export(path, checks, checkpoint(args.checkpoint) if args.checkpoint else None)
    limits = dict(join={engine: dict(tagger=0.5, redecode=0.5) for engine in ENGINES}, lowercase=0.5)
    if args.thresholds:
        tuned = json.loads(args.thresholds.read_text())
        limits = dict(join={engine: dict(tagger=tuned["join"][engine]["tagger"], redecode=tuned["join"][engine]["redecode"])
                            for engine in ENGINES if engine in tuned["join"]},
                      lowercase=tuned["lowercase"])
    config.update(weights_sha256=digest(path), thresholds={"en": limits})
    (directory / "tagger_config.json").write_text(json.dumps(config, indent=2) + "\n")
    processor = sentencepiece.SentencePieceProcessor(model_file=str(LOCAL / "english.model"))
    text, parts, boundaries = sample(processor, edges)
    fixture = predict(model, processor, text, parts, boundaries)
    attention_fixture(directory / "attention.f32", len(fixture["ids"]))
    stress = " ".join([text] * (CONTEXT // len(fixture["ids"]) + 2))
    fixture.update(text=text, stress=stress)
    (directory / "reference.json").write_text(json.dumps(fixture))
    extended = list(spans(stress, edges))
    seams = [i for i in range(1, len(extended)) if before(stress, extended, i).strip() in TERMINALS]
    long = predict(model, processor, stress, extended, seams)
    (directory / "windows.json").write_text(json.dumps(dict(long, text=stress)))
    # Exercise zero-width byte pieces and a word wider than the encoder context.
    oversized = chr(0x10400) * (CONTEXT // 4 + 16) + chr(0x10401)
    edge = predict(model, processor, oversized, list(spans(oversized, edges)), [])
    (directory / "fallback.json").write_text(json.dumps(dict(edge, text=oversized)))
    print("Words, tokens, logits:", len(parts), len(fixture["ids"]), len(fixture["logits"]))
    print("Weights:", path.stat().st_size, "bytes")


if __name__ == "__main__":
    main()
