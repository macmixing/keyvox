"""Reads and writes JSON Lines files."""
import json


def read_jsonl(path):
    with open(path, encoding="utf-8") as handle:
        return [json.loads(line) for line in handle]


def write_jsonl(path, rows):
    with open(path, "w", encoding="utf-8") as handle:
        for row in rows:
            handle.write(json.dumps(row, ensure_ascii=False) + "\n")


def chat_row(system, user, assistant):
    """One training row in the chat format MLX LoRA reads."""
    return {
        "messages": [
            {"role": "system", "content": system},
            {"role": "user", "content": user},
            {"role": "assistant", "content": assistant},
        ]
    }


def dictated_and_answer(row):
    """The dictated text and the finished answer of a training row."""
    _, user, assistant = row["messages"]
    return user["content"], assistant["content"]


def read_training_pairs(path):
    return [dictated_and_answer(row) for row in read_jsonl(path)]
