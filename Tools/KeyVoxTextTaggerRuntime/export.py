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
from labels import labelable
from runtime_candidates import sentence_period, stray_candidates


def sample(processor, edges):
    with WINDOWS.open() as lines:
        for line in lines:
            text = json.loads(line)["text"]
            parts = list(spans(text, edges))
            if len(parts) != 40 or not all(labelable(text, parts, i) for i in range(len(parts))):
                continue
            boundaries = [i for i in range(1, len(parts)) if sentence_period(text, parts, i)]
            if not boundaries:
                continue
            if len(processor.encode(text)) == 60 and stray_candidates(text, parts, processor):
                return text, parts, boundaries
            # Clean prose rarely holds a stray common capital; capitalize one mid-sentence word so
            # the parity fixture exercises both heads at the exact 40-word / 60-token benchmark size.
            for start, end, word in parts[1:]:
                if not word.islower():
                    continue
                edited = text[:start] + word.capitalize() + text[end:]
                if len(processor.encode(edited)) != 60:
                    continue
                edited_parts = list(spans(edited, edges))
                if len(edited_parts) == 40 and stray_candidates(edited, edited_parts, processor):
                    return edited, edited_parts, boundaries
    raise ValueError("No qualifying benchmark window")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--checkpoint", type=Path)
    parser.add_argument("--head", type=Path, help="Output layers from dictation_heads.py")
    parser.add_argument("--thresholds", type=Path, help="Their English cut-offs JSON")
    args = parser.parse_args()
    if bool(args.checkpoint) != bool(args.head):
        parser.error("--checkpoint and --head go together")
    directory = args.directory
    directory.mkdir(exist_ok=True, parents=True)
    torch.set_num_threads(1)
    edges, config = prepare(directory)
    path = directory / "tagger-v1.kvdt"
    with (directory / "gemm.bin").open("wb") as checks:
        model = export(path, checks, checkpoint(args.checkpoint, args.head) if args.checkpoint else None)
    limits = json.loads(args.thresholds.read_text()) if args.thresholds else dict(wrong_period=0.5, stray_capital=0.5)
    config.update(weights_sha256=digest(path), thresholds={"en": limits})
    (directory / "tagger_config.json").write_text(json.dumps(config, indent=2) + "\n")
    processor = sentencepiece.SentencePieceProcessor(model_file=str(LOCAL / "english.model"))
    text, parts, boundaries = sample(processor, edges)
    fixture = predict(model, processor, text, parts, boundaries, stray_candidates(text, parts, processor))
    attention_fixture(directory / "attention.f32", len(fixture["ids"]))
    stress = " ".join([text] * (CONTEXT // len(fixture["ids"]) + 2))
    fixture.update(text=text, stress=stress)
    (directory / "reference.json").write_text(json.dumps(fixture))
    extended = list(spans(stress, edges))
    periods = [i for i in range(1, len(extended)) if sentence_period(stress, extended, i)]
    long = predict(model, processor, stress, extended, periods, stray_candidates(stress, extended, processor))
    (directory / "windows.json").write_text(json.dumps(dict(long, text=stress)))
    # Exercise zero-width byte pieces and a word wider than the encoder context.
    oversized = "so. " + chr(0x10400) * (CONTEXT // 4 + 16) + chr(0x10401)
    edge = predict(model, processor, oversized, list(spans(oversized, edges)), [1], [])
    (directory / "fallback.json").write_text(json.dumps(dict(edge, text=oversized)))
    print("Words, tokens, logits:", len(parts), len(fixture["ids"]), len(fixture["logits"]))
    print("Weights:", path.stat().st_size, "bytes")


if __name__ == "__main__":
    main()
