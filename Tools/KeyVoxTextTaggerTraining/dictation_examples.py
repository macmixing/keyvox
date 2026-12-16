"""Read sentence periods and capitals inside sentences from dictation captures, labeled from human references.

The inputs are the frozen encoder's serialized W8A32 outputs, the numbers the Swift runtime computes."""
from concurrent.futures import ProcessPoolExecutor
from functools import cache
import json
from typing import NamedTuple

import numpy as np
import sentencepiece
import torch

from dataset import LOCAL  # First: it puts the sibling tools on the import path.
from capital_labels import stray_capitals
from index_table import vocabulary
from labels import before
from mark_labels import mark_actions
from phrases import spans
from piece_scores import frequent
from reference import boundary_triples
from runtime_candidates import sentence_period, stray_candidates

# What a period head answers: the period stays, the sentences join and the next word loses its capital, or
# they join and it keeps it.
KEEP, JOIN_AND_LOWER, JOIN = range(3)


class Examples(NamedTuple):
    # The states of the word itself, then of the words beside it, then a constant.
    inputs: np.ndarray
    # Class zero keeps the text as it is.
    labels: np.ndarray
    speakers: np.ndarray
    engines: np.ndarray
    # The clip and the word in its transcript the example comes from.
    clips: np.ndarray
    words: np.ndarray

    def where(self, rows):
        return Examples(*(column[rows] for column in self))


def joined(parts):
    return Examples(*map(np.concatenate, zip(*parts, strict=True)))


def load(model):
    global encoder, processor, edges
    torch.set_num_threads(1)
    encoder = model
    processor = sentencepiece.SentencePieceProcessor(model_file=str(LOCAL / "english.model"))
    edges = set(vocabulary())


@cache
def references(path):
    return json.loads(path.read_text())


def tagged(capture):
    """Whether the app tags this capture as English. For an engine that reports no language the app goes by
    the configured one or by the text, and dictation in another language is left alone."""
    code = capture.get("languageCode") or "en"
    return code.replace("_", "-").split("-")[0].lower() == "en"


def captures(files):
    """The captures in some KeyVoxEvalRunner output files that the app tags."""
    for path in files:
        yield from filter(tagged, json.loads(path.read_text()))


def batches(pairs, size=256):
    """The capture files of every (captures folder, references) pair in groups for one worker each."""
    for folder, reference in pairs:
        files = sorted(folder.glob("*.json"))
        for start in range(0, len(files), size):
            yield files[start:start + size], reference


def opens_sentence(word):
    return frequent(word, processor)


def capitalized(word):
    return len(word) > 1 and word[0].isupper() and word[1:].islower()


def initial_capital(word):
    """Whether the word carries a capital first letter and no other, at any length, as the period head reads
    the word after a period."""
    return word[:1].isupper() and word[1:] == word[1:].lower()


def other_capitals(text, parts, judged):
    """Every other capitalized word that follows a word or a comma."""
    return [i for i in range(1, len(parts)) if i not in judged and (word := parts[i][2]).isalpha()
            and capitalized(word) and ((gap := before(text, parts, i)).isspace() or gap.strip() == ",")]


def labeled(capture, reference):
    """The words of a capture, its sentence periods with their classes and its capitals inside a sentence as
    (stray, judged). A period or a misheard capital the reference cannot tell about is left out."""
    text = capture["inlineText"]
    parts = list(spans(text, edges))
    periods = [i for i in range(1, len(parts)) if sentence_period(text, parts, i)]
    actions = mark_actions(text, reference, periods, opens_sentence) if periods else {}
    judged = set(stray_candidates(text, parts, processor))
    strays = stray_capitals(text, reference, sorted([*periods, *judged, *other_capitals(text, parts, judged)]))
    classes = {}
    for i in periods:
        if actions[i] is None:
            continue
        stray, heard = strays[i]
        lowers = stray and heard and initial_capital(parts[i][2])
        classes[i] = KEEP if actions[i] == "keep" else JOIN_AND_LOWER if lowers else JOIN
    capitals = {i: (stray, i in judged) for i, (stray, heard) in strays.items()
                if i not in periods and (heard or i in judged)}
    return parts, classes, capitals


@torch.inference_mode()
def read_batch(batch):
    """The sentence periods of some capture files and the capitals in them that the runtime judges."""
    files, reference_path = batch
    periods, capitals = [], []
    for capture in captures(files):
        reference = references(reference_path).get(capture["id"])
        if not reference:
            continue
        text, about = capture["inlineText"], (reference["speaker"], capture["provider"], capture["id"])
        parts, classes, found = labeled(capture, reference["text"])
        strays = {i: stray for i, (stray, judged) in found.items() if judged}
        if not classes and not strays:
            continue
        _, triples, pairs = boundary_triples(encoder, processor, text, parts, list(classes), list(strays))
        constant = np.ones(1, np.float32)
        for i, around in zip(classes, triples, strict=True):
            periods.append((np.concatenate([*around, constant]), classes[i], *about, i))
        for i, beside in zip(strays, pairs, strict=True):
            capitals.append((np.concatenate([*beside, constant]), int(strays[i]), *about, i))
    return [Examples(*map(np.array, zip(*rows, strict=True))) if rows else None for rows in (periods, capitals)]


def read(model, pairs, workers):
    """The sentence periods and the capitals of every (captures folder, references) pair."""
    with ProcessPoolExecutor(workers, initializer=load, initargs=(model,)) as pool:
        found = zip(*pool.map(read_batch, batches(pairs)), strict=True)
        return [joined([part for part in kind if part is not None]) for kind in found]
