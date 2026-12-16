"""Choose the cut-off of an output layer from its scores on dev examples."""
import numpy as np


def cutoff(scores, wrong, sources, target, floor):
    """The lowest score at which the share of right edits reaches the target over all examples and the floor
    within every source that has an edit, moved halfway to the next lower score. One when no score does."""
    levels = np.unique(scores)[::-1]
    found = 1.0
    for level, below in zip(levels, [*levels[1:], levels[-1]], strict=True):
        edited = scores >= level
        if wrong[edited].mean() >= target and all(
                wrong[edited & (sources == source)].mean() >= floor for source in np.unique(sources[edited])):
            found = float(level + below) / 2
    return found
