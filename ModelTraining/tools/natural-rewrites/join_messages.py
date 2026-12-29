#!/usr/bin/env python3
"""Joins the messages of gen_messages.py with their slips and their Polished versions.

A message is kept only when its text is clean. Its slips are used only when taking them out gives
the message back, and the Polished version only when it keeps the facts and the voice.
"""
import argparse
import json
from collections import Counter

from jsonl import read_jsonl
from message_faults import edit_fault, message_fault
from slip_marks import (
    adds_only_stumbles,
    gives_back,
    meant,
    only_takes_back,
    said,
    tidy,
    with_new_details,
)


def spoken_with_slips(message, marked):
    """What was said, the message it now stands for, and what happened to the slips."""
    if gives_back(marked, message):
        if only_takes_back(marked):
            return said(marked), message, "ok"
        outcome = "drops a detail"
    else:
        outcome = "off"
    if "[[" not in marked:
        return None, message, outcome
    if adds_only_stumbles(message, said(marked)):
        return said(marked), message, "rescued"
    corrected = meant(marked)
    if (
        only_takes_back(marked)
        and not message_fault(corrected)
        and with_new_details(message, corrected, None)
    ):
        return said(marked), corrected, "other detail"
    return None, message, outcome


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("messages", help='rows with a "text"')
    parser.add_argument("slips", help='rows with a "marked" version')
    parser.add_argument("edits", help='rows with a "polished" version')
    parser.add_argument("output")
    args = parser.parse_args()

    slips = {row["id"]: row["marked"] for row in read_jsonl(args.slips)}
    edits = {row["id"]: row["polished"] for row in read_jsonl(args.edits)}
    outcomes = Counter()
    with open(args.output, "w", encoding="utf-8") as output:
        for row in read_jsonl(args.messages):
            message = tidy(row["text"])
            fault = message_fault(message)
            outcomes["message", fault or "ok"] += 1
            if fault:
                continue
            spoken, meant_message, polished = None, message, None
            if row["id"] in slips:
                spoken, meant_message, outcome = spoken_with_slips(message, tidy(slips[row["id"]]))
                outcomes["slips", outcome] += 1
            if row["id"] in edits:
                polished = tidy(edits[row["id"]])
                fault = edit_fault(message, polished)
                outcomes["edit", fault or "ok"] += 1
                polished = None if fault else polished
            if meant_message != message:
                message, polished = with_new_details(message, meant_message, polished)
            joined = {"id": row["id"], "casual": message, "polished": polished}
            if spoken:
                joined["say"] = spoken
            output.write(json.dumps(joined, ensure_ascii=False) + "\n")
    for (part, outcome), count in sorted(outcomes.items()):
        print(part, outcome, count)


if __name__ == "__main__":
    main()
