"""Static byte-normalized range ANS for independently addressable blocks."""
from bisect import bisect_right
from collections import Counter
import struct

PRECISION = 12
TOTAL = 1 << PRECISION
MINIMUM = 1 << 23


class Codebooks:
    def __init__(self, blocks):
        histograms = {}
        for block in blocks:
            for context, value in block:
                if context >= 0:
                    if context not in histograms:
                        histograms[context] = Counter()
                    histograms[context][value] += 1
        self.tables = {}
        self.serialized = bytearray()
        for context, counts in sorted(histograms.items()):
            # Give even the rarest symbol a slot, apportion the rest cumulatively.
            total = sum(counts.values())
            start = seen = 0
            table = self.tables[context] = {}
            self.serialized.extend(struct.pack("<HH", context, len(counts)))
            for i, (value, count) in enumerate(sorted(counts.items()), 1):
                seen += count
                end = i + seen * (TOTAL - len(counts)) // total
                table[value] = (start, end - start)
                self.serialized.extend(struct.pack("<BH", value, end))
                start = end

    def encode(self, symbols):
        state, output = MINIMUM, bytearray()
        for context, value in reversed(symbols):
            if context < 0:
                # Uniform fields consume their exact bit width.
                bits = -context
                if not 0 <= value < 1 << bits or bits > 23:
                    raise ValueError("Field exceeds rANS precision")
                while state >= (MINIMUM << 8) >> bits:
                    output.append(state & 255)
                    state >>= 8
                state = (state << bits) | value
            else:
                start, frequency = self.tables[context][value]
                while state >= ((MINIMUM << 8) >> PRECISION) * frequency:
                    output.append(state & 255)
                    state >>= 8
                quotient, remainder = divmod(state, frequency)
                state = (quotient << PRECISION) + start + remainder
        return struct.pack("<I", state) + output[::-1]


def read_tables(data, cursor, end):
    tables = {}
    while cursor < end:
        context, count = struct.unpack_from("<HH", data, cursor)
        cursor += 4
        limits, symbols = [0], []
        for _ in range(count):
            value, stop = struct.unpack_from("<BH", data, cursor)
            cursor += 3
            limits.append(stop)
            symbols.append(value)
        tables[context] = limits, symbols
    return tables


class Reader:
    def __init__(self, tables, block):
        self.tables, self.block = tables, block
        self.state, = struct.unpack_from("<I", block)
        self.cursor = 4

    def get(self, context):
        if context < 0:
            value = self.state & ((1 << -context) - 1)
            self.state >>= -context
        else:
            limits, symbols = self.tables[context]
            slot = self.state % TOTAL
            i = bisect_right(limits, slot) - 1
            value = symbols[i]
            self.state = (limits[i+1] - limits[i]) * (self.state >> PRECISION) + slot - limits[i]
        while self.state < MINIMUM:
            self.state = (self.state << 8) | self.block[self.cursor]
            self.cursor += 1
        return value

    def finish(self):
        if self.cursor != len(self.block) or self.state != MINIMUM:
            raise ValueError("Incomplete entropy stream")
