"""Lossless English table. Each TSV record is an independently readable span block."""
from base64 import b85decode, b85encode
from itertools import chain
from os.path import commonprefix
import lzma

SCHEMA = 2
BLOCK = 16384
LIMIT = 8


def order(span):
    # Keep capitalization variants together without locale-dependent comparison.
    raw = span.encode()
    return raw.lower(), raw


def write(path, ranked):
    keys = sorted(set(ranked).union(chain.from_iterable(ranked.values())), key=order)
    ids = {key: i for i, key in enumerate(keys)}
    with path.open("wb") as out:
        for start in range(0, len(keys), BLOCK):
            block = keys[start:start + BLOCK]
            names, sizes, targets = bytearray(), bytearray(), bytearray()
            previous = block[0].encode()
            for i, key in enumerate(block, start):
                current = key.encode()
                if i != start:
                    shared = min(255, len(commonprefix((previous, current))))
                    names.append(shared)
                    names.extend(current[shared:])
                    names.append(0)
                previous = current
                choices = ranked.get(key, ())
                sizes.append(len(choices))
                for choice in choices:
                    targets.extend(ids[choice].to_bytes(3, "little"))
            payload = len(block).to_bytes(2, "little") + sizes + names + targets
            data = lzma.compress(payload, filters=[dict(id=lzma.FILTER_LZMA2, dict_size=512 * 1024)])
            out.write(block[0].encode() + b"\t" + b85encode(data) + b"\n")


def read(path):
    keys, refs = [], {}
    with path.open("rb") as rows:
        for line in rows:
            if len(keys) % BLOCK:
                raise ValueError("Short interior span block")
            first, encoded = line.rstrip(b"\n").split(b"\t")
            data = lzma.decompress(b85decode(encoded), memlimit=1024 * 1024)
            count = int.from_bytes(data[:2], "little")
            if not 1 <= count <= BLOCK:
                raise ValueError("Invalid block size")
            start = len(keys)
            keys.append(first.decode())
            cursor = count + 2
            previous = first
            for _ in range(1, count):
                shared = data[cursor]
                end = data.index(0, cursor + 1)
                previous = previous[:shared] + data[cursor + 1:end]
                keys.append(previous.decode())
                cursor = end + 1
            sizes = data[2:count + 2]
            if len(data) - cursor != 3 * sum(sizes):
                raise ValueError("Invalid reference count")
            for i, size in enumerate(sizes, start):
                if size > LIMIT:
                    raise ValueError("Too many alternatives")
                if size:
                    end = cursor + 3 * size
                    refs[i] = [int.from_bytes(data[j:j + 3], "little") for j in range(cursor, end, 3)]
                    cursor = end
    if not refs or keys != sorted(set(keys), key=order):
        raise ValueError("Empty or unordered table")
    result = {}
    for i, choices in refs.items():
        if min(choices) < 0 or max(choices) >= len(keys) or i in choices or len(set(choices)) != len(choices):
            raise ValueError("Invalid alternative IDs")
        result[keys[i]] = [keys[j] for j in choices]
    return result
