#!/usr/bin/env python3
"""The teacher lists everyday situations and names, so the messages written later do not sound alike.

Every row belongs to a list: "situations", "first_names", "towns", "brands" or "businesses".
"""
import argparse
import random
import re

from jsonl import write_jsonl
from teacher import Teacher

SPEAKERS = [
    "a teenager", "a college student", "a nurse", "a plumber", "an electrician",
    "a software engineer", "a product manager", "a retired teacher", "a new parent",
    "a grandparent", "a line cook", "a farmer", "a truck driver", "a small business owner",
    "a real estate agent", "a lawyer", "an accountant", "a mechanic", "a musician",
    "a wedding planner", "a warehouse supervisor", "a school principal", "a dental assistant",
    "a dog groomer", "a construction foreman", "a graduate researcher", "a freelancer",
    "a designer", "a sales rep", "a caregiver", "a landlord", "a tenant", "a coach",
    "a volunteer organizer", "a photographer", "a hairdresser", "a bus driver",
    "a police dispatcher", "a pharmacist", "an office manager", "a data analyst", "a writer",
    "a podcaster", "an immigrant writing to family", "a soldier", "a flight attendant",
    "a social worker", "a carpenter", "a startup founder", "a person looking for work",
    "a customer with a complaint", "a neighbor", "a friend in a group chat",
    "someone going through a breakup", "someone recovering from surgery", "a gamer",
    "a student teacher", "a church secretary", "a hiker", "a car buyer", "a home cook",
]
KINDS = [
    "texts to friends or family",
    "messages to coworkers",
    "emails",
    "voice notes",
    "notes to self",
    "instructions for someone else",
    "questions or requests to an AI assistant",
    "reviews or complaints",
    "stories about something that happened",
    "plans and logistics",
    "opinions and rants",
    "journal entries",
    "reports or status updates",
    "thank-yous, apologies or bad news",
    "explanations of how something works",
]
FIRST_NAMES = [
    "common American first names",
    "first names common in Britain and Ireland",
    "Spanish and Latin American first names",
    "Indian first names",
    "Nigerian, Ghanaian and Kenyan first names",
    "Arabic and Persian first names",
    "Chinese, Korean, Japanese and Vietnamese first names as written in English",
    "Eastern European first names",
]
OTHER_LISTS = {
    "towns": "mid-sized towns and cities in English speaking countries",
    "brands": "everyday brands, apps and stores people mention in conversation",
    "businesses": "made-up names of small local businesses",
}
BATCH_SIZE = 96
PREFILL_BATCH_SIZE = 16
MAX_TOKENS = 600


def situations_request(speaker, kind):
    return (
        f"List 14 very different, specific, everyday situations in which {speaker} would dictate "
        f"something into their phone or computer. Kind of text: {kind}. One line each, 8 to 20 "
        "words, concrete and unusual rather than typical, no names of people, no numbering."
    )


def list_request(subject):
    return f"List 60 {subject}. One per line, no numbering, nothing else."


def listed_items(answer):
    lines = [re.sub(r"^[\s\d.*-]+", "", line) for line in answer.split("\n") if line.strip()]
    return [line.strip().strip("*") for line in lines]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("teacher", help="folder or name of the teacher model")
    parser.add_argument("output", help="rows to write")
    parser.add_argument("seed", type=int)
    args = parser.parse_args()

    teacher = Teacher(args.teacher)
    lists = [("first_names", subject) for subject in FIRST_NAMES] + list(OTHER_LISTS.items())
    pairs = [(speaker, kind) for speaker in SPEAKERS for kind in KINDS]
    random.Random(args.seed).shuffle(pairs)
    requests = [list_request(subject) for _, subject in lists]
    requests += [situations_request(speaker, kind) for speaker, kind in pairs]
    answers = teacher.answer(
        [teacher.chat(None, request) for request in requests],
        max_tokens=MAX_TOKENS,
        batch_size=BATCH_SIZE,
        prefill_batch_size=PREFILL_BATCH_SIZE,
        temp=0.9,
        top_p=0.95,
    )

    rows = [
        {"list": name, "subject": subject, "text": entry}
        for (name, subject), answer in zip(lists, answers)
        for entry in listed_items(answer)
    ]
    rows += [
        {"list": "situations", "speaker": speaker, "kind": kind, "text": line}
        for (speaker, kind), answer in zip(pairs, answers[len(lists) :])
        for line in listed_items(answer)
        if 5 <= len(line.split()) <= 30
    ]
    write_jsonl(args.output, rows)
    print(len(rows), "rows")


if __name__ == "__main__":
    main()
