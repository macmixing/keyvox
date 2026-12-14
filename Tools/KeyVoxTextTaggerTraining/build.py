"""Generate and verify every English training shard before publishing its manifest."""
from concurrent.futures import ProcessPoolExecutor

from calibration import CONFIG
from manifest import publish
from opportunities import build_index
from partition import jobs, produce
from shard_audit import audit, summarize
from unique_inputs import deduplicate


def main():
    workers = CONFIG["partitions"]
    sites = build_index(workers)
    with ProcessPoolExecutor(max_workers=workers) as pool:
        parts = list(pool.map(produce, jobs(sites)))
    with ProcessPoolExecutor(max_workers=workers) as pool:
        deduplicate(parts, pool)
        training, shards = summarize(list(pool.map(audit, parts)))
    publish(training, shards)
    print(training["round_trips"], "verified examples")


if __name__ == "__main__":
    main()
