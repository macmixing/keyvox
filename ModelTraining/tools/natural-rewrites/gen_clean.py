#!/usr/bin/env python3
"""The teacher writes finished messages in a spoken voice. They are the Casual targets."""
import argparse
import json
import random
import time

import teacher_prompts as prompts
from teacher import Teacher

BATCH_SIZE = 96


def choices_for(focus):
    """The details and lengths a message can be asked for."""
    if focus == "numbers":
        details = [
            f"It contains {detail}, chosen fresh and not copied from this instruction."
            for detail in prompts.NUMBER_DETAILS
        ]
        return details, prompts.LENGTHS[:4]
    if focus == "keep":
        return prompts.KEPT_DETAILS, prompts.LENGTHS[:5]
    if focus == "mix":
        return [""] * 20 + prompts.DETAILS + prompts.KEPT_DETAILS, prompts.LENGTHS
    return [""] * 14 + prompts.DETAILS, prompts.LENGTHS


def weighted(options, rng):
    return rng.choices([option for option, _ in options], [weight for _, weight in options])[0]


def request(details, lengths, rng):
    """Asks for a few messages of one length, each with its own speaker and subject."""
    length = weighted(lengths, rng)
    count = 3 if "long" in length else 5
    items = "\n".join(
        f"{i + 1}. Speaker: {rng.choice(prompts.SPEAKERS)}. "
        f"It is {rng.choice(prompts.KINDS)}, about {rng.choice(prompts.TOPICS)}. "
        f"Voice: {rng.choice(prompts.VOICES)}. {rng.choice(details)}"
        for i in range(count)
    )
    user = (
        f"Write {count} separate dictated messages, each being {length}:\n{items}\n\n"
        "If a detail does not fit naturally, ignore it. Do not mention the speaker's job unless "
        f"it matters. Return only a JSON array of {count} strings."
    )
    examples = "- " + "\n- ".join(prompts.EXAMPLES)
    return (prompts.WRITER + examples).replace("{rhythm}", weighted(prompts.RHYTHMS, rng)), user


def messages_in(answer):
    try:
        found = json.loads(answer[answer.index("[") : answer.rindex("]") + 1])
    except ValueError:
        return []
    return [text for text in found if isinstance(text, str) and text.strip()]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("teacher", help="folder or name of the teacher model")
    parser.add_argument("output", help="messages are added to the end of this file")
    parser.add_argument("seed", type=int)
    parser.add_argument("minutes", type=float, help="start no new batch after this long")
    parser.add_argument("focus", nargs="?", choices=["numbers", "keep", "mix"])
    args = parser.parse_args()

    rng = random.Random(args.seed)
    teacher = Teacher(args.teacher)
    details, lengths = choices_for(args.focus)
    end = time.time() + args.minutes * 60
    seen, total = set(), 0
    with open(args.output, "a", encoding="utf-8") as output:
        while time.time() < end:
            chats = [teacher.chat(*request(details, lengths, rng)) for _ in range(BATCH_SIZE)]
            started, added = time.time(), 0
            answers = teacher.answer(
                chats, 1500, BATCH_SIZE, prefill_batch_size=16, temp=0.9, top_p=0.95
            )
            for answer in answers:
                for text in messages_in(answer):
                    if text.lower() not in seen:
                        seen.add(text.lower())
                        output.write(json.dumps({"clean": text.strip()}, ensure_ascii=False) + "\n")
                        added += 1
            total += added
            output.flush()
            print(f"{total} items, +{added} in {time.time() - started:.0f}s", flush=True)


if __name__ == "__main__":
    main()
