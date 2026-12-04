# Laravel V benchmark

[![Benchmark](https://github.com/laravelv/benchmark/actions/workflows/bench.yml/badge.svg)](https://github.com/laravelv/benchmark/actions/workflows/bench.yml) [![Version](https://img.shields.io/github/v/tag/laravelv/benchmark)](https://github.com/laravelv/benchmark/releases)

Continuous benchmark: **Laravel V** (`laravelv/laravel`) vs **Laravel Go** (the official [`laravel/go`](https://github.com/laravel/go) framework, `go.laravel.com`) on the same machine, same route, same load. Methodology follows the [2026 framework benchmarking](https://github.com/laravel/laravel-framework-benchmarking-2026): same route, same load, same host — reduced here to a single `GET /` so CI runs in minutes.

## Methodology

- Endpoint: `GET /` returning `Home` (both servers)
- Load: **20,000 requests, concurrency 200**, 1,000 warmup requests
- Host: `localhost`
- V server: built with `v -prod`, served on `:8080`
- Go server: `CGO_ENABLED=0 go build` of `go-server/`, served on `:8000` via `PORT=8000`
- Load generator: `bench/load.py` (stdlib-only)

## Latest results

<!-- RESULTS -->
_Last run: 2026-12-04T10:53:49+00:00 · `GET /` · 20000 reqs, concurrency 200 · laravel-v @ `1b62b55` · go.laravel.com `v0.1.1` · Linux 7.0.0-1020-azure x86_64_

| Framework | Requests/sec | Duration | RAM (MB) | Failed |
| --------- | -----------: | -------: | -------: | -----: |
| Laravel V | 2540.54 | 7.87 s | 0.00 | 0 |
| Laravel Go | 1779.13 | 11.24 s | 0.00 | 0 |
<!-- /RESULTS -->

Full history: [`results/history.jsonl`](results/history.jsonl).

## Run locally

```sh
git clone https://github.com/laravelv/laravel.git  # into ./laravel
bash bench/run.sh          # builds both, measures, writes results/latest.json
python3 bench/report.py results/latest.json   # fold into history + README
```

Tune with `N`, `C`, `WARMUP`, `V_PORT`, `GO_PORT` env vars. Requires Go ≥ 1.27 for `go-server/` (`go.laravel.com` v0.1.1+).

## CI

[`bench.yml`](.github/workflows/bench.yml) runs on every push here, nightly, manually, and whenever `laravelv/laravel` pushes — via `repository_dispatch` — then commits the numbers back here and posts a summary.

To wire the Laravel V repo, keep this workflow there (needs a `BENCH_DISPATCH_TOKEN` secret: a PAT with repo access to this repo):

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
          gh api repos/laravelv/benchmark/dispatches
          -f event_type=laravel
          -f client_payload[sha]=${{ github.sha }}
        env:
          GH_TOKEN: ${{ secrets.BENCH_DISPATCH_TOKEN }}
```

To re-pin the Go framework version from a dispatch, use `event_type=laravel-go` with `client_payload[laravel_go_version]=<version>` (or the `laravel_go_version` workflow input).

## License

MIT — see [LICENSE](LICENSE).
