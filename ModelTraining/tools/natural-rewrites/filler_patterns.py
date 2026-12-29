"""Finds a "like" and a "you know" that only fill a pause, by the words around them."""
import re

# After a verb, a preposition or a comma, and before a number, an amount or another full phrase.
LIKE = re.compile(
    r"""(?: \b(?: is|was|are|were|be|been|'s|'re|'m|for|only|says?|said|just|had|have|has|got|get
              |gets|needs?|and|so|or|in|at|to|with|about|of|took|takes|cost|costs
              |owes?\ (?:me|him|her|us|them)|already|literally|actually|there's|brings?|meets?)
        | ,)
    \ like,?\ (?= \$?\d|super|really|so|not|no|every|the\ (?:best|worst|most|only)|one|two|three
              |four|five|six|seven|eight|nine|ten|zero|half|totally|completely|always|never
              |obsessed|literally|kind\ of|sort\ of|way|too|very|all|most|fine|I\b|we\b|you\b)""",
    re.I | re.X,
)
YOU_KNOW = re.compile(r"(?:, you know(?:,|\.|\?)|^You know, |\bI mean, )")
