"""Finds text that a training row shares with a test message."""
import re

from jsonl import read_jsonl

RUN_LENGTH = 5


def word_runs(text):
    """Every five-word run in the text."""
    words = re.findall(r"[a-z0-9']+", text.lower())
    return {
        " ".join(words[i : i + RUN_LENGTH])
        for i in range(len(words) - RUN_LENGTH + 1)
    }


def overlap_keys(text):
    """Every five-word run, or the whole text when it is shorter than one run."""
    text = text.replace("’", "'")
    words = re.findall(r"[a-z0-9']+", text.lower())
    whole = {" ".join(words)} if len(words) < RUN_LENGTH else set()
    return word_runs(text) | whole


def test_file_keys(paths):
    """The overlap keys of every test message, with its first accepted answers."""
    keys = set()
    for path in paths:
        for row in read_jsonl(path):
            for text in [row["text"]] + row["casual"][:1] + row["polished"][:1]:
                keys |= overlap_keys(text)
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


def swift_string_keys(paths):
    """The overlap keys of the longer string literals in Swift test files."""
    keys = set()
    for path in paths:
        with open(path, encoding="utf-8") as handle:
            source = handle.read()
        for literal in re.findall(r'"((?:[^"\\]|\\.){12,})"', source):
            keys |= overlap_keys(literal.replace("\\n", " "))
    return keys
