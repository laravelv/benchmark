#!/usr/bin/env python3
"""Fold a bench run into the repo: history, latest, README table.

Usage: report.py <run.json>
  - appends the run to results/history.jsonl
  - copies it to results/latest.json
  - rewrites the README section between <!-- RESULTS --> markers
"""

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RESULTS = ROOT / "results"
README = ROOT / "README.md"

START = "<!-- RESULTS -->"
END = "<!-- /RESULTS -->"


def row(name: str, r: dict) -> str:
    return (
        f"| {name} | {r['req_per_sec']:.2f} | {r['duration_s']:.2f} s "
        f"| {r.get('ram_mb', 0):.2f} | {r.get('failed', 0)} |"
    )


def table(doc: dict) -> str:
    res = doc["results"]
    sha = doc.get("laravel_sha", "?")
    rver = doc.get("laravel_rust_version", "?")
    return "\n".join(
        [
            START,
            f"_Last run: {doc['timestamp']} · `{doc['endpoint']}` · "
            f"{doc['requests']} reqs, concurrency {doc['concurrency']} · "
            f"laravel-v @ `{sha}` · laravel-rust `{rver}` · {doc.get('runner', '')}_",
            "",
            "| Framework | Requests/sec | Duration | RAM (MB) | Failed |",
            "| --------- | -----------: | -------: | -------: | -----: |",
            row("Laravel V", res["laravel-v"]),
            row("Laravel Rust", res["laravel-rust"]),
            END,
        ]
    )


def main() -> None:
    run = json.loads(Path(sys.argv[1]).read_text())
    RESULTS.mkdir(exist_ok=True)
    with open(RESULTS / "history.jsonl", "a") as f:
        f.write(json.dumps(run) + "\n")
    (RESULTS / "latest.json").write_text(json.dumps(run, indent=2) + "\n")

    text = README.read_text()
    before, _, rest = text.partition(START)
    _, _, after = rest.partition(END)
    if not before or not after:
        raise SystemExit("README results markers not found")
    README.write_text(before + table(run) + after)
    print("README + results updated")


if __name__ == "__main__":
    main()
