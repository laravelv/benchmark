# laravel-rust-bench

Continuous benchmark: **Laravel V** (`laravel-v/laravel`) vs **Laravel Rust** (the `laravel-rust` crate) on the same machine, same route, same load.

## Methodology

- Endpoint: `GET /` returning `Home` (both servers)
- Load: **20,000 requests, concurrency 200**, 1,000 warmup requests
- Host header: `localhost` (the Rust server rejects `127.0.0.1`)
- V server: built with `v -prod`, served on `:8080`
- Rust server: `cargo build --release`, served on `:8000`
- Load generator: `bench/load.py` (stdlib-only)

## Latest results

<!-- RESULTS -->
_Last run: 2026-12-03T00:00:00+00:00 (manual baseline) · `GET /` · 20000 reqs, concurrency 200 · laravel-v @ `main` · laravel-rust `0.1.5` · Windows 11, V 0.5.2, Rust release, localhost_

| Framework | Requests/sec | Duration | RAM (MB) | Failed |
| --------- | -----------: | -------: | -------: | -----: |
| Laravel V | 9862.77 | 2.03 s | 28.29 | 0 |
| Laravel Rust | 8208.22 | 2.44 s | 19.13 | 0 |
<!-- /RESULTS -->

Full history: [`results/history.jsonl`](results/history.jsonl).

## Run locally

```sh
git clone https://github.com/laravel-v/laravel.git  # into ./laravel
bash bench/run.sh          # builds both, measures, writes results/latest.json
python3 bench/report.py results/latest.json   # fold into history + README
```

Tune with `N`, `C`, `WARMUP`, `V_PORT`, `RUST_PORT` env vars.

## CI

[`bench.yml`](.github/workflows/bench.yml) runs on every push here, nightly, manually, and whenever `laravel-v/laravel` (or `laravel-rust`, once it exists) pushes — via `repository_dispatch` — then commits the numbers back here and posts a summary.

To wire a source repo, add this workflow there (needs a `BENCH_DISPATCH_TOKEN` secret: a PAT with repo access to this repo):

```yaml
name: Notify bench
on:
  push:
    branches: [main]
jobs:
  dispatch:
    if: ${{ secrets.BENCH_DISPATCH_TOKEN != '' }}
    runs-on: ubuntu-latest
    steps:
      - run: >
          gh api repos/laravel-v/laravel-rust-bench/dispatches
          -f event_type=laravel
          -f client_payload[sha]=${{ github.sha }}
        env:
          GH_TOKEN: ${{ secrets.BENCH_DISPATCH_TOKEN }}
```

Use `event_type=laravel-rust` (and optionally `client_payload[laravel_rust_version]=<new version>`) from the Rust side.
