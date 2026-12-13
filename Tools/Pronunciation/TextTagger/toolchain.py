"""Build only the Phonetisaurus FST tools against pinned Apple Silicon dependencies."""
import re
import subprocess
import tarfile
import tempfile
import zipfile
from pathlib import Path

from pins import PINS, SOURCES, WORK, fetch
from verify import verify_pins


def build():
    verify_pins(PINS)
    fetch()
    prefix = WORK / "fst"
    for name in ("openfst", "ngram"):
        with zipfile.ZipFile(SOURCES / name) as package:
            member, = [m for m in package.namelist() if m.startswith("pkg-")]
            with package.open(member) as stream, tarfile.open(fileobj=stream, mode="r|zst") as tar:
                tar.extractall(prefix, filter="data")

    with tempfile.TemporaryDirectory() as tmp:
        with tarfile.open(SOURCES / "phonetisaurus") as archive:
            archive.extractall(tmp, filter="data")
        src, = Path(tmp).glob("Phonetisaurus-*/src")
        # Upstream still uses the pre-1.8 OpenFst C++ names.
        for path in [*src.glob("bin/*.cc"), *src.glob("lib/*.cc"), *src.glob("include/*.h")]:
            code = re.sub(r"\bFLAGS_", "FST_FLAGS_", path.read_text())
            code = re.sub(r"\bMap\b", "ArcMap", code)
            path.write_text(re.sub(r"\b(u?int(?:32|64))\b", r"\1_t", code))

        for tool in ("align", "arpa2wfst", "g2pfst"):
            binary = prefix / "bin" / ("phonetisaurus-" + tool)
            libraries = ["lib/util.cc"]
            if tool == "align":
                libraries.extend(["lib/LatticePruner.cc", "lib/M2MFstAligner.cc"])
            subprocess.run([
                "clang++", "-std=c++17", "-O2", f'-DGIT_REVISION="{src.parent.name}"',
                "-I.", "-I3rdparty/utfcpp", f"-I{prefix}/include", f"-L{prefix}/lib",
                f"-Wl,-rpath,{prefix}/lib", f"bin/{binary.name}.cc", *libraries,
                "-lfst", "-o", binary,
            ], cwd=src, check=True)


if __name__ == "__main__":
    build()
