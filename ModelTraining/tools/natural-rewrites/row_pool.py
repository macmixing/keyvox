"""The packed form of a dataset: every different row once, and for each file the rows it holds."""
import lzma

POOL = "rows.jsonl.xz"


def order_name(name):
    """The row list that stands for one .jsonl file."""
    return name.removesuffix(".jsonl") + ".rows.xz"


def write_packed(path, content):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(lzma.compress(content, preset=9 | lzma.PRESET_EXTREME))


def write_order(path, numbers):
    write_packed(path, "".join(f"{number}\n" for number in numbers).encode("ascii"))


def read_order(path):
    return [int(line) for line in lzma.decompress(path.read_bytes()).split()]


def join_lines(lines):
    return b"".join(line + b"\n" for line in lines)


def split_lines(content):
    """The rows of a .jsonl file. Only a line feed ends one, because a message can hold others."""
    return content.removesuffix(b"\n").split(b"\n")
