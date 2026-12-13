"""Replay the serialized spelling and rank streams against the Phase 2 table."""
from itertools import chain
from hashlib import sha256
import struct

from entropy import Reader, read_tables
from table import order
from packed_table import BYTE, DIRECTORY, HEADER, PREVIOUS_ROW, PREVIOUS_TARGET


def verify(data, table, affixes):
    keys = sorted(set(table).union(chain.from_iterable(table.values())), key=order)
    magic, step, count, longest, edges, size = HEADER.unpack_from(data)
    if (magic, count, longest) != (b"KVS2", len(keys), max(len(key.split()) for key in table)):
        raise ValueError("Invalid header")
    start = HEADER.size + edges
    if data[HEADER.size:start].decode().splitlines() != affixes:
        raise ValueError("Invalid edge lexicon")
    tables = read_tables(data, start, start + size)
    groups = (count + step - 1) // step
    base = start + size + groups * DIRECTORY.size
    offsets = list(DIRECTORY.iter_unpack(data[start+size:base])) + [(len(data)-base, 0)]
    digest = sha256()
    for group, (offset, length) in enumerate(offsets[:-1]):
        a = base + offset
        names = Reader(tables, data[a:a+length])
        links = Reader(tables, data[a+length:base+offsets[group+1][0]])
        previous, rows = b"", []
        for i in range(group*step, min(count, (group+1)*step)):
            raw = bytearray(previous[:names.get(0)])
            for _ in range(names.get(1)):
                raw.append(names.get(BYTE + (raw[-1] if raw else 0)))
            repeated = raw == previous
            previous = bytes(raw)
            case = names.get(2)
            if case == 255:
                for j in range(len(raw)):
                    if names.get(-1):
                        raw[j] -= 32
            elif case:
                raw[case-1] -= 32
            ids = []
            for rank in range(links.get(3 + repeated)):
                code = links.get(5 + 2*bool(rank) + repeated)
                if code >= PREVIOUS_ROW:
                    target = rows[-(code-PREVIOUS_ROW)][links.get(9 + repeated)]
                else:
                    bits = code % PREVIOUS_TARGET
                    payload = links.get(-bits)
                    delta = (1 << (bits-1)) + (payload >> 1)
                    origin = i if code < PREVIOUS_TARGET else ids[-1]
                    target = origin - delta if payload & 1 else origin + delta
                if not 0 <= target < count:
                    raise ValueError("Invalid ranked reference")
                ids.append(target)
            rows.append(ids)
            if raw.decode() != keys[i] or [keys[j] for j in ids] != table.get(keys[i], []):
                raise ValueError(f"Packed table mismatch at {i}")
            digest.update(raw)
            digest.update(struct.pack("<BB" + "I"*len(ids), 0, len(ids), *ids))
        names.finish()
        links.finish()
    return digest.hexdigest()
