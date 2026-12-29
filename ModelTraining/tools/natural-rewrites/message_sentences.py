"""Splits a finished message into its sentences."""
import re

# Not after a title or a time of day, whose period does not end the sentence.
SENTENCE_BREAK = re.compile(
    r"(?<=[.?!])(?<!Mr\.)(?<!Dr\.)(?<!Ms\.)(?<!Mrs\.)(?<!St\.)(?<!a\.m\.)(?<!p\.m\.)[\"']? +"
)


def line_sentences(line):
    sentences, start = [], 0
    for match in SENTENCE_BREAK.finditer(line):
        sentences.append(line[start : match.end()].rstrip())
        start = match.end()
    return sentences + [line[start:]] if line[start:] else sentences


def message_sentences(text):
    return [
        sentence
        for line in text.split("\n")
        if line.strip()
        for sentence in line_sentences(line)
    ]


def each_line(text, change):
    """The text with every line that holds words changed, and its paragraph breaks kept."""
    return "\n".join(change(line) if line.strip() else line for line in text.split("\n"))
