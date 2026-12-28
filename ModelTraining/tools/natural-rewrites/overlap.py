"""Finds text that a training row shares with a test message."""
import glob
import re

from jsonl import read_jsonl

RUN_LENGTH = 5
# For test messages made of everyday phrases, which share short runs with everything.
LOOSE_RUN_LENGTH = 7


def word_runs(text, length=RUN_LENGTH):
    """Every run of this many words in the text."""
    words = re.findall(r"[a-z0-9']+", text.lower())
    return {" ".join(words[i : i + length]) for i in range(len(words) - length + 1)}


def overlap_keys(text, length=RUN_LENGTH):
    """Every run of this many words, or the whole text when it is shorter than one run."""
    text = text.replace("’", "'")
    words = re.findall(r"[a-z0-9']+", text.lower())
    whole = {" ".join(words)} if len(words) < length else set()
    return word_runs(text, length) | whole


def test_texts(row):
    """The texts of a test message that no training row may repeat.

    These are its dictation and the first accepted answers, or the finished message of a recording
    that sayrows.py wrote.
    """
    if "say" in row:
        return [row["casual"]]
    return [row["text"]] + row["casual"][:1] + row["polished"][:1]


def test_file_keys(paths, length=RUN_LENGTH):
    """The overlap keys of every test message."""
    keys = set()
    for path in paths:
        for row in read_jsonl(path):
            for text in test_texts(row):
                keys |= overlap_keys(text, length)
    return keys


def answer_key(text):
    """The words of an answer, to find it inside another one."""
    return " ".join(re.findall(r"[a-z0-9$%']+", text.lower().replace("’", "'")))


def validation_keys(path):
    """The answers of a validation file."""
    return {answer_key(row["messages"][2]["content"]) for row in read_jsonl(path)}


def holds_answer(text, keys):
    """Whether any of the answers is inside the text."""
    key = answer_key(text)
    return any(answer in key for answer in keys)


def swift_string_keys(paths, length=RUN_LENGTH):
    """The overlap keys of the longer string literals in Swift test files."""
    keys = set()
    for path in paths:
        with open(path, encoding="utf-8") as handle:
            source = handle.read()
        for literal in re.findall(r'"((?:[^"\\]|\\.){12,})"', source):
            keys |= overlap_keys(literal.replace("\\n", " "), length)
    return keys


def app_check_keys(model_training, length=RUN_LENGTH):
    """The overlap keys of the app's own checks of the adapters."""
    return swift_string_keys(
        glob.glob(
            model_training
            + "/../Packages/KeyVoxLocalInference/Tests/KeyVoxLocalInferenceTests/*LiveTests.swift"
        ),
        length,
    )


def add_test_file_options(parser):
    parser.add_argument(
        "--test-files",
        nargs="*",
        default=[],
        help=f"test messages no new row may share {RUN_LENGTH} words in a row with",
    )
    parser.add_argument(
        "--loose-test-files",
        nargs="*",
        default=[],
        help=f"test messages made of everyday phrases, where it takes {LOOSE_RUN_LENGTH} words",
    )


class TestMessages:
    """Every test message, to find the rows that share a run of words with one."""

    def __init__(self, model_training, test_files, loose_test_files):
        self.keys = test_file_keys(test_files) | app_check_keys(model_training)
        self.loose_keys = test_file_keys(loose_test_files, LOOSE_RUN_LENGTH)

    def overlap(self, *texts):
        return any(
            overlap_keys(text) & self.keys
            or overlap_keys(text, LOOSE_RUN_LENGTH) & self.loose_keys
            for text in texts
        )
