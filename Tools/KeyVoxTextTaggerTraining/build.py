"""Generate and verify every English training shard before publishing its manifest."""
from concurrent.futures import ProcessPoolExecutor

from calibration import CONFIG
from manifest import publish
from opportunities import build_index
from partition import jobs, produce, produce_additional
from shard_audit import audit, summarize
from unique_inputs import deduplicate


def main():
    workers = CONFIG["partitions"]
    sites = build_index(workers)
    with ProcessPoolExecutor(max_workers=workers) as pool:
        parts, requests = [], []
        for part, extra in pool.map(produce, jobs(sites)):
            parts.append(part)
            requests.extend(extra)
        parts.append(pool.submit(produce_additional, sites, requests).result())
    with ProcessPoolExecutor(max_workers=workers) as pool:
        deduplicate(parts, pool)
        training, shards = summarize(list(pool.map(audit, parts)))
    publish(training, shards)
    print(training["round_trips"], "verified examples")


if __name__ == "__main__":
    main()
