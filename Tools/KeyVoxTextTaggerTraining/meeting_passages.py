"""Find the passages of one person's speech in a meeting, from a sentence start to a sentence end."""
from typing import NamedTuple

SECONDS = 8, 27
# A longer silence ends a passage.
LONGEST_PAUSE = 3
# Silence kept around a passage, where the person is silent that long.
MARGIN = 0.3


class Token(NamedTuple):
    start: float
    end: float
    # None for speech without a transcript.
    text: str | None
    is_mark: bool


def turns(stream):
    """Runs of speech without an untranscribed stretch or a long silence."""
    run = []
    for token in [*stream, None]:
        if run and (token is None or token.text is None or token.start - run[-1].end > LONGEST_PAUSE):
            yield run
            run = []
        if token and token.text is not None:
            run.append(token)


def passages(stream):
    """The longest passages that run from a sentence start to a sentence end."""
    for run in turns(stream):
        ends = [i + 1 for i, token in enumerate(run) if token.is_mark and token.text in ".?!"]
        start = 0
        while start < len(run):
            fitting = [end for end in ends if end > start
                       and SECONDS[0] <= run[end - 1].end - run[start].start <= SECONDS[1]]
            if fitting:
                yield run[start:fitting[-1]]
                start = fitting[-1]
            else:
                start = next((end for end in ends if end > start), len(run))


def written(passage):
    text = ""
    for token in passage:
        text += token.text if token.is_mark or not text else " " + token.text
    return text


def passage_cuts(stream):
    """Every passage and where to cut the recording: in the silence around it, no nearer to other speech than
    halfway."""
    spoken = [token for token in stream if token]
    for passage in passages(stream):
        start, end = passage[0].start, passage[-1].end
        before = max((token.end for token in spoken if token.end <= start and token.start < start), default=0)
        after = min((token.start for token in spoken if token.start >= end and token not in passage),
                    default=end + MARGIN)
        yield passage, (max(start - MARGIN, (before + start) / 2), min(end + MARGIN, (after + end) / 2))
