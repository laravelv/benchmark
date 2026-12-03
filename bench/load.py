#!/usr/bin/env python3
"""Minimal stdlib HTTP load generator.

Usage: load.py <url> <requests> <concurrency> [warmup]

Runs <warmup> throwaway requests, then <requests> timed requests across
<concurrency> threads and prints one JSON line with the result.
"""

import json
import sys
import time
import urllib.request
from concurrent.futures import ThreadPoolExecutor


def hit(url: str) -> tuple:
    try:
        with urllib.request.urlopen(url, timeout=30) as r:
            body = r.read()
            return r.status, len(body)
    except Exception:
        return -1, 0


def main() -> None:
    url = sys.argv[1]
    n = int(sys.argv[2])
    c = int(sys.argv[3])
    warmup = int(sys.argv[4]) if len(sys.argv) > 4 else 1000

    with ThreadPoolExecutor(max_workers=c) as ex:
        list(ex.map(lambda _: hit(url), range(warmup)))
        start = time.perf_counter()
        results = list(ex.map(lambda _: hit(url), range(n)))
        dur = time.perf_counter() - start

    ok = sum(1 for s, _ in results if s == 200)
    print(
        json.dumps(
            {
                "url": url,
                "requests": n,
                "concurrency": c,
                "warmup": warmup,
                "duration_s": round(dur, 3),
                "req_per_sec": round(n / dur, 2),
                "ok": ok,
                "failed": n - ok,
            }
        )
    )


if __name__ == "__main__":
    main()
