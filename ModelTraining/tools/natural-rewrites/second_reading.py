"""The teacher reads an edited version next to its dictation and says whether it holds up."""
import time

import teacher_prompts as prompts
from teacher import SharedStart

BATCH_SIZE = 384


def reading_chat(teacher, instructions, dictated, edited):
    def question(dictated, edited):
        return f"DICTATION:\n{dictated}\n\nEDITED:\n{edited}"

    examples = [
        (question(said, answer), verdict) for said, answer, verdict in prompts.READER_EXAMPLES
    ]
    return teacher.chat(instructions, question(dictated, edited), examples)


def verdicts(teacher, instructions, pairs):
    """Yields the place of every pair and its verdict, "OK" or "BAD", the short ones first."""
    start = SharedStart(
        teacher,
        reading_chat(teacher, instructions, "Alpha.", "x"),
        reading_chat(teacher, instructions, "Zebra.", "x"),
    )
    order = sorted(range(len(pairs)), key=lambda place: len(pairs[place][0]))
    started = time.time()
    for i in range(0, len(order), BATCH_SIZE):
        batch = order[i : i + BATCH_SIZE]
        answers = teacher.answer(
            [reading_chat(teacher, instructions, *pairs[place]) for place in batch],
            3,
            batch_size=96,
            prefill_batch_size=16,
            starts=[start] * len(batch),
        )
        for place, answer in zip(batch, answers):
            yield place, answer.strip()
        count = i + len(batch)
        print(f"{count}/{len(order)} {count / (time.time() - started):.1f}/s", flush=True)
