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
_Last run: 2027-01-02T10:10:24+00:00 · `GET /` · 20000 reqs, concurrency 200 · laravel-v @ `46a5c03` · go.laravel.com `v0.2.0` · Linux 7.0.0-1024-azure x86_64_

| Framework | Requests/sec | Duration | p95 latency | RAM (MB) | Failed |
| --------- | -----------: | -------: | ----------: | -------: | -----: |
| Laravel V | 19324.94 | 1.03 s | 28.44 ms | 23.70 | 0 |
| Bare V | 20083.41 | 1.00 s | 27.64 ms | 22.35 | 0 |
| Laravel Go | 10889.69 | 1.84 s | 62.55 ms | 40.80 | 0 |
| Bare Go | 20878.24 | 0.96 s | 28.96 ms | 15.50 | 0 |
<!-- /RESULTS -->

## Recent history

<!-- HISTORY -->
| Date (UTC) | laravel-v | go version | V req/s | Bare V | Laravel Go | Bare Go | Rust req/s |
| ---------- | --------- | ---------- | ------: | -----: | ---------: | ------: | --------: |
| 2027-01-02 | `46a5c03` | `v0.2.0` | 19324.94 | 20083.41 | 10889.69 | 20878.24 | - |
| 2027-01-01 | `46a5c03` | `v0.2.0` | 23986.83 | 24105.62 | 11515.30 | 23375.13 | - |
| 2026-12-31 | `46a5c03` | `v0.2.0` | 14258.35 | 15159.66 | 7358.53 | 14520.86 | - |
| 2026-12-30 | `46a5c03` | `v0.2.0` | 21058.22 | 24295.04 | 10677.64 | 22608.17 | - |
| 2026-12-29 | `46a5c03` | `v0.2.0` | 20469.31 | 21996.31 | 10995.88 | 20869.31 | - |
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
