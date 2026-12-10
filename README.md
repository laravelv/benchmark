# Laravel V benchmark

[![Benchmark](https://github.com/laravelv/benchmark/actions/workflows/bench.yml/badge.svg)](https://github.com/laravelv/benchmark/actions/workflows/bench.yml) [![Integration](https://github.com/laravelv/benchmark/actions/workflows/integration.yml/badge.svg)](https://github.com/laravelv/benchmark/actions/workflows/integration.yml) [![Version](https://img.shields.io/github/v/tag/laravelv/benchmark)](https://github.com/laravelv/benchmark/releases)

Continuous benchmark: **Laravel V** (`laravelv/skeleton`) vs **bare V** (`v-server/`, plain `veb`) vs **Laravel Go** (the official [`laravel/go`](https://github.com/laravel/go) framework, `go.laravel.com`) vs **bare Go** (`go-server-bare/`, stdlib `net/http`) — same route, same load, same host. The bare servers measure framework overhead, not JSON shapes. Methodology follows the [2026 framework benchmarking](https://github.com/laravel/laravel-framework-benchmarking-2026): same route, same load, same host — reduced here to a single `GET /` so CI runs in minutes.

## Methodology

- Endpoint: `GET /` returning `{"home":"Home"}` (all four servers)
- Load: **20,000 requests, concurrency 200**, 1,000 warmup requests
- Host: `localhost`
- V servers: built with `v -prod`, served on `:8080` (Laravel V) and `:8090` (bare V)
- Go servers: `CGO_ENABLED=0 go build`, served on `:8000` (Laravel Go) and `:8010` (bare Go) via `PORT`
- Load generator: `bench/load.vsh` (worker pool over `net/http`)

## Latest results

<!-- RESULTS -->
_Last run: 2026-12-10T20:09:21+00:00 · `GET /` · 20000 reqs, concurrency 200 · laravel-v @ `a221348` · go.laravel.com `v0.2.0` · Linux 7.0.0-1024-azure x86_64_

| Framework | Requests/sec | Duration | p95 latency | RAM (MB) | Failed |
| --------- | -----------: | -------: | ----------: | -------: | -----: |
| Laravel V | 13943.32 | 1.43 s | 35.82 ms | 23.34 | 0 |
| Bare V | 15583.65 | 1.28 s | 32.24 ms | 22.63 | 0 |
| Laravel Go | 7298.05 | 2.74 s | 95.41 ms | 38.57 | 0 |
| Bare Go | 14455.24 | 1.38 s | 36.44 ms | 15.71 | 0 |
<!-- /RESULTS -->

## Recent history

<!-- HISTORY -->
| Date (UTC) | laravel-v | go version | V req/s | Bare V | Laravel Go | Bare Go | Rust req/s |
| ---------- | --------- | ---------- | ------: | -----: | ---------: | ------: | --------: |
| 2026-12-10 | `a221348` | `v0.2.0` | 13943.32 | 15583.65 | 7298.05 | 14455.24 | - |
| 2026-12-09 | `5a707b8` | `v0.1.1` | 18333.09 | 18795.27 | 7904.27 | 17834.64 | - |
| 2026-12-08 | `5a707b8` | `v0.1.1` | 15038.80 | 18390.68 | 7948.56 | 17795.25 | - |
| 2026-12-07 | `5a707b8` | `v0.1.1` | 19033.26 | 18874.39 | 8319.26 | 18264.25 | - |
| 2026-12-06 | `5a707b8` | `v0.1.1` | 21835.24 | 22507.44 | 9956.63 | 22245.94 | - |
<!-- /HISTORY -->

Full history: [`results/history.jsonl`](results/history.jsonl).

## Run locally

Requires V (for `bench/*.vsh` and the V servers) and Go ≥ 1.27 (for `go-server/` + `go-server-bare/`). No Python, no shell scripts — everything is V:

```sh
git clone https://github.com/laravelv/skeleton.git  # into ./laravel
v run bench/run.vsh          # builds all four, measures, writes results/latest.json
v run bench/report.vsh results/latest.json   # fold into history + README
```

Tune with `N`, `C`, `WARMUP`, `V_PORT`, `V_BARE_PORT`, `GO_PORT`, `GO_BARE_PORT` env vars.

## CI

[`bench.yml`](.github/workflows/bench.yml) runs on every push here, nightly, manually, and whenever `laravelv/skeleton` pushes — via `repository_dispatch` — then commits the numbers back here and posts a summary.

[`integration.yml`](.github/workflows/integration.yml) is the org-wide interop gate: on every push here, nightly, manually, and whenever `laravelv/skeleton` or `laravelv/laravel` push, it proves everything sits on each other — framework `vet`+`test`, skeleton `fmt`/`vet`/`-check`/tests/bench/docs gates plus a `-prod` build, all seven `laravelv.*` packages `vet`+`test`, a consumer importing `laravel` + every `laravelv.*` package together, and the docs site build — then posts the gate table as the job summary.

To wire the Laravel V repos, keep a notify workflow in each (needs a `BENCH_DISPATCH_TOKEN` secret: a PAT with repo access to this repo). `laravelv/skeleton` sends `event_type=laravel`, `laravelv/laravel` sends `event_type=framework`, both with `client_payload[sha]`:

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
