"""Offline tagger-only policy and generated table checks."""
import json
import re

from table import SCHEMA, read
from pins import HERE, OUTPUT, PINS, ROOT, digest

POLICY = {
    "wikinews-archive": ("CC-BY-2.5 / CC-BY-4.0", "https://dumps.wikimedia.org/enwikinews/{0}/enwikinews-{0}-pages-articles.xml.bz2"),
    "oasst1": ("Apache-2.0", "https://huggingface.co/datasets/OpenAssistant/oasst1/resolve/{}/2023-04-12_oasst_ready.messages.jsonl.gz"),
    "libriheavy-small": ("Apache-2.0", "https://huggingface.co/datasets/pkufool/libriheavy_long/resolve/{}/libriheavy_cuts_small.jsonl.gz"),
    "libriheavy-large": ("Apache-2.0", "https://huggingface.co/datasets/pkufool/libriheavy_long/resolve/{}/libriheavy_cuts_large.jsonl.gz"),
    "libriheavy": ("Apache-2.0", "https://huggingface.co/datasets/pkufool/libriheavy_long/resolve/{}/libriheavy_cuts_medium.jsonl.gz"),
    "wikinews": ("CC-BY-2.5", "https://huggingface.co/datasets/izumi-lab/wikinews-en-20230728/resolve/{}/data/train-00000-of-00001-0a340a98021bbf76.parquet"),
    "wildchat": ("ODC-By-1.0", "https://huggingface.co/datasets/allenai/WildChat-4.8M/resolve/{}/data/"),
    "cmudict": ("BSD-2-Clause", "https://raw.githubusercontent.com/cmusphinx/cmudict/{}/cmudict.dict"),
    "scowl": ("MIT-like (SCOWL Copyright)", "https://codeload.github.com/en-wl/wordlist/tar.gz/{}"),
    "tatoeba-full": ("CC-BY-2.0-FR", "https://downloads.tatoeba.org/exports/per_language/eng/eng_sentences.tsv.bz2"),
    "oasst2": ("Apache-2.0", "https://huggingface.co/datasets/OpenAssistant/oasst2/resolve/{}/2023-11-05_oasst2_ready.messages.jsonl.gz"),
    "profanity-list": ("MIT", "https://raw.githubusercontent.com/dsojevic/profanity-list/{}/en.json"),
    "hatecheck": ("CC-BY-4.0", "https://raw.githubusercontent.com/paul-rottger/hatecheck-data/{}/test_suite_cases.csv"),
    "phonetisaurus": ("BSD-3-Clause", "https://codeload.github.com/AdolfVonKleist/Phonetisaurus/tar.gz/{}"),
    "openfst": ("Apache-2.0", "https://conda.anaconda.org/conda-forge/osx-arm64/{}.conda"),
    "ngram": ("Apache-2.0", "https://conda.anaconda.org/conda-forge/osx-arm64/{}.conda"),
}


def verify_pins(pins):
    if len(pins) != len(POLICY) or {p["id"] for p in pins} != POLICY.keys():
        raise ValueError("Missing, duplicate or unapproved tagger source")
    licenses = (HERE / "LICENSES.md").read_text()
    for pin in pins:
        name, rev = pin["id"], pin["revision"]
        license_id, template = POLICY[name]
        pattern = r"[0-9a-f]{40}"
        if name == "tatoeba-full":
            pattern = r"\d{4}-\d\d-\d\d \d\d:\d\d:\d\d"
        elif name == "wikinews-archive":
            pattern = r"\d{8}"
        elif name in ("openfst", "ngram"):
            pattern = name + r"-[\d.]+-[a-z0-9]+_\d+"
        if name == "wildchat":
            shards = pin["shards"]
            if set(shards) != {f"train-{i:05}-of-{len(shards):05}.parquet" for i in range(len(shards))}:
                raise ValueError("Incomplete WildChat snapshot")
            hashes = list(shards.values())
        else:
            hashes = [pin["sha256"]]
        if (not re.fullmatch(pattern, rev) or pin["url"] != template.format(rev)
                or pin["license"] != license_id or not hashes
                or not all(re.fullmatch("[a-f0-9]{64}", h) for h in hashes)
                or f"| {name} | {license_id} |" not in licenses):
            raise ValueError(f"Invalid tagger license or pin: {name}")
    if "Tools/Pronunciation/TextTagger/LICENSES.md" not in (ROOT / "THIRD_PARTY_NOTICES.md").read_text():
        raise ValueError("Missing tagger attribution")


def verify_table(directory):
    table = directory / "sound-alike-groups-en.tsv"
    config = json.loads((directory / "tagger_config.json").read_text())
    if config.get("schema") != SCHEMA or digest(table) != config["sound_alike_sha256"]["en"]:
        raise ValueError("English sound-alike table schema or hash mismatch")
    read(table)


if __name__ == "__main__":
    verify_pins(PINS)
    verify_table(OUTPUT)
    print("Text tagger source licenses and English table hash verified.")
