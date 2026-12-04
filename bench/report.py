#!/usr/bin/env python3
"""Fold a bench run into the repo: history, latest, README tables.

Usage: report.py <run.json> [--rewrite]
  - default: append the run to results/history.jsonl, copy it to
    results/latest.json, and regenerate the README tables.
  - --rewrite: regenerate the README tables from the existing history
    without appending (safe to re-run).
"""

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RESULTS = ROOT / "results"
README = ROOT / "README.md"

START = "<!-- RESULTS -->"
END = "<!-- /RESULTS -->"
HSTART = "<!-- HISTORY -->"
HEND = "<!-- /HISTORY -->"


def row(name: str, r: dict) -> str:
    return (
        f"| {name} | {r['req_per_sec']:.2f} | {r['duration_s']:.2f} s "
        f"| {r.get('ram_mb', 0):.2f} | {r.get('failed', 0)} |"
    )


def goversion(doc: dict) -> str:
    return doc.get('laravel_go_version') or doc.get('laravel_rust_version') or '?'


def num(x) -> str:
    return f'{x:.2f}' if isinstance(x, (int, float)) else '?'


def second_result(res: dict) -> tuple:
    """(name, result) for the non-V framework, old or new schema."""
    if 'laravel-go' in res:
        return 'Go', res['laravel-go']
    if 'laravel-rust' in res:
        return 'Rust', res['laravel-rust']
    return '?', {}


def table(doc: dict) -> str:
    res = doc["results"]
    sha = doc.get("laravel_sha", "?")
    gver = goversion(doc)
    return "\n".join(
        [
            START,
            f"_Last run: {doc['timestamp']} · `{doc['endpoint']}` · "
            f"{doc['requests']} reqs, concurrency {doc['concurrency']} · "
            f"laravel-v @ `{sha}` · go.laravel.com `{gver}` · {doc.get('runner', '')}_",
            "",
            "| Framework | Requests/sec | Duration | RAM (MB) | Failed |",
            "| --------- | -----------: | -------: | -------: | -----: |",
            row("Laravel V", res["laravel-v"]),
            row("Laravel Go", res["laravel-go"]),
            END,
        ]
    )


def history_table(docs: list) -> str:
    recent = docs[-5:]
    lines = [
        HSTART,
        "| Date (UTC) | laravel-v | go version | V req/s | Other req/s |",
        "| ---------- | --------- | ---------- | ------: | ----------: |",
    ]
    for doc in reversed(recent):
        res = doc["results"]
        name, second = second_result(res)
        lines.append(
            f"| {doc['timestamp'][:10]} | `{doc.get('laravel_sha', '?')}` "
            f"| `{goversion(doc)}` "
            f"| {num(res.get('laravel-v', {}).get('req_per_sec'))} "
            f"| {name} {num(second.get('req_per_sec'))} |"
        )
    lines.append(HEND)
    return "\n".join(lines)


def render(readme_text: str, latest: dict, history: list) -> str:
    before, _, rest = readme_text.partition(START)
    _, _, after = rest.partition(END)
    if not before or not after:
        raise SystemExit("README results markers not found")
    out = before + table(latest) + after
    if HSTART in out and HEND in out:
        hbefore, _, wrest = out.partition(HSTART)
        _, _, wafter = wrest.partition(HEND)
        out = hbefore + history_table(history) + wafter
    return out


def main() -> None:
    rewrite = '--rewrite' in sys.argv
    args = [a for a in sys.argv[1:] if a != '--rewrite']
    run_path = Path(args[0])
    run = json.loads(run_path.read_text())
    RESULTS.mkdir(exist_ok=True)
    hist_file = RESULTS / "history.jsonl"
    if not rewrite:
        with open(hist_file, "a") as f:
            f.write(json.dumps(run) + "\n")
        (RESULTS / "latest.json").write_text(json.dumps(run, indent=2) + "\n")
    history = []
    if hist_file.exists():
        for line in hist_file.read_text().splitlines():
            line = line.strip()
            if line:
                history.append(json.loads(line))
    latest = history[-1] if history else run
    README.write_text(render(README.read_text(), latest, history))
    print("README + results updated")


if __name__ == "__main__":
    main()
