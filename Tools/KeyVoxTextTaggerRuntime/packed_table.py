"""Front-code folded UTF-8 spellings and encode ranked references in local blocks."""
from itertools import chain
import struct

from entropy import Codebooks
from table import order

BLOCK = 96
HEADER = struct.Struct("<4sIIIII")
DIRECTORY = struct.Struct("<IH")
# Contexts 0..2 encode prefix/suffix lengths and casing, 3..10 encode ranks.
BYTE = 11
PREVIOUS_TARGET = 32
PREVIOUS_ROW = 64


def spelling(raw, previous):
    folded = raw.lower()
    shared = 0
    for left, right in zip(folded, previous):
        if left != right:
            break
        shared += 1
    yield 0, shared
    yield 1, len(raw) - shared
    for pos in range(shared, len(raw)):
        yield BYTE + (folded[pos-1] if pos else 0), folded[pos]
    changed = [i for i, (a, b) in enumerate(zip(raw, folded)) if a != b]
    if len(changed) < 2:
        yield 2, changed[0] + 1 if changed else 0
    else:
        yield 2, 255
        for a, b in zip(raw, folded):
            yield -1, int(a != b)


def ranks(i, choices, cache, repeated):
    yield 3 + repeated, len(choices)
    for rank, target in enumerate(choices):
        context = 5 + 2*bool(rank) + repeated
        delta = target - i
        if target in cache:
            row, slot = cache[target]
            if delta.bit_length() > 6 or i-row == 1:
                yield context, PREVIOUS_ROW + i-row
                yield 9 + repeated, slot
                cache[target] = i, rank
                continue
        kind = 0
        if rank:
            relative = target - choices[rank-1]
            if relative.bit_length() + 2 < delta.bit_length():
                kind, delta = PREVIOUS_TARGET, relative
        bits = delta.bit_length()
        yield context, kind + bits
        # The highest magnitude bit is implicit. Use its slot for sign.
        yield -bits, ((abs(delta) ^ (1 << (bits-1))) << 1) | int(delta < 0)
        cache[target] = i, rank


def records(keys, table, ids):
    for first in range(0, len(keys), BLOCK):
        previous, cache = b"", {}
        names, links = [], []
        for i in range(first, min(first+BLOCK, len(keys))):
            key = keys[i]
            raw = key.encode()
            if not 0 < len(raw) < 255 or b"\0" in raw:
                raise ValueError("Invalid key length or content")
            names.extend(spelling(raw, previous))
            choices = [ids[value] for value in table.get(key, ())]
            folded = raw.lower()
            links.extend(ranks(i, choices, cache, folded == previous))
            previous = folded
        yield names, links


def pack(table, affixes):
    keys = sorted(set(table).union(chain.from_iterable(table.values())), key=order)
    ids = {key: i for i, key in enumerate(keys)}
    books = Codebooks(chain.from_iterable(records(keys, table, ids)))
    offsets, streams = bytearray(), bytearray()
    for names, links in records(keys, table, ids):
        spelling_stream = books.encode(names)
        offsets.extend(DIRECTORY.pack(len(streams), len(spelling_stream)))
        streams.extend(spelling_stream)
        streams.extend(books.encode(links))
    edges = "\n".join(affixes).encode()
    return (HEADER.pack(b"KVS2", BLOCK, len(keys), max(len(k.split()) for k in table),
                        len(edges), len(books.serialized))
            + edges + books.serialized + offsets + streams)
