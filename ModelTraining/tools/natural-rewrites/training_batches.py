"""Puts training rows of like length into batches of about the same number of tokens."""
import json

# Batches come in few shapes, so the compiled training step is reused.
LENGTHS = (96, 128, 160, 192, 256, 320, 384, 512, 640, 768, 1024, 1280, 1536, 2048)
# How far rows of other lengths may move into a batch, so an epoch does not repeat the one before.
LENGTH_JITTER = 24


def encoded(line, tokenizer):
    """The tokens of a training row, and how many of them come before the answer."""
    messages = json.loads(line)["messages"]
    tokens = list(tokenizer.apply_chat_template(messages, tokenize=True))
    prompt = tokenizer.apply_chat_template(
        messages[:-1], tokenize=True, add_generation_prompt=True
    )
    # The template ends with a line break, which the app never asks for.
    while (
        tokens
        and tokens[-1] != tokenizer.eos_token_id
        and not tokenizer.decode([tokens[-1]]).strip()
    ):
        tokens.pop()
    return tokens, len(prompt)


def batch_length(longest):
    return next(length for length in LENGTHS if longest <= length)


def batches(rows, tokens_per_batch, rng):
    """Batches of row numbers. Long rows come in small batches, so all cost about the same."""
    order = sorted(
        range(len(rows)), key=lambda i: len(rows[i][0]) + rng.random() * LENGTH_JITTER
    )
    out, batch = [], []
    for i in order:
        length = batch_length(max(len(rows[j][0]) for j in batch + [i]))
        if batch and length * (len(batch) + 1) > tokens_per_batch:
            out.append(batch)
            batch = []
        batch.append(i)
    if batch:
        out.append(batch)
    rng.shuffle(out)
    return out


def padded(rows, batch, tokens_per_batch):
    """The tokens of a batch, and 1 for every token of an answer. Empty rows fill it up."""
    length = batch_length(max(len(rows[i][0]) for i in batch))
    tokens, scored = [], []
    for i in batch:
        row, prompt = rows[i]
        padding = length - len(row)
        tokens.append(row + [0] * padding)
        scored.append([0.0] * (prompt - 1) + [1.0] * (len(row) - prompt) + [0.0] * padding)
    while len(tokens) < tokens_per_batch // length:
        tokens.append([0] * length)
        scored.append([0.0] * (length - 1))
    return tokens, scored
