# Laravel V benchmark

[![Benchmark](https://github.com/laravelv/benchmark/actions/workflows/bench.yml/badge.svg)](https://github.com/laravelv/benchmark/actions/workflows/bench.yml) [![Integration](https://github.com/laravelv/benchmark/actions/workflows/integration.yml/badge.svg)](https://github.com/laravelv/benchmark/actions/workflows/integration.yml) [![Version](https://img.shields.io/github/v/tag/laravelv/benchmark)](https://github.com/laravelv/benchmark/releases)

Continuous benchmark: **Laravel V** (`laravelv/laravel`) vs **bare V** (`v-server/`, plain `veb`) vs **Laravel Go** (the official [`laravel/go`](https://github.com/laravel/go) framework, `go.laravel.com`) vs **bare Go** (`go-server-bare/`, stdlib `net/http`) — same route, same load, same host. The bare servers measure framework overhead, not JSON shapes. Methodology follows the [2026 framework benchmarking](https://github.com/laravel/laravel-framework-benchmarking-2026): same route, same load, same host — reduced here to a single `GET /` so CI runs in minutes.

## Methodology

- Endpoint: `GET /` returning `{"home":"Home"}` (all four servers)
- Load: **20,000 requests, concurrency 200**, 1,000 warmup requests
- Host: `localhost`
- V servers: built with `v -prod`, served on `:8080` (Laravel V) and `:8090` (bare V)
- Go servers: `CGO_ENABLED=0 go build`, served on `:8000` (Laravel Go) and `:8010` (bare Go) via `PORT`
- Load generator: `bench/load.vsh` (worker pool over `net/http`)

## Latest results

<!-- RESULTS -->
_Last run: 2026-12-04T11:28:19+00:00 · `GET /` · 20000 reqs, concurrency 200 · laravel-v @ `364730c` · go.laravel.com `v0.1.1` · Linux 7.0.0-1020-azure x86_64_

| Framework | Requests/sec | Duration | RAM (MB) | Failed |
| --------- | -----------: | -------: | -------: | -----: |
| Laravel V | 2558.55 | 7.82 s | 0.00 | 0 |
| Laravel Go | 1795.99 | 11.14 s | 0.00 | 0 |
<!-- /RESULTS -->

## Recent history

<!-- HISTORY -->
| Date (UTC) | laravel-v | go version | V req/s | Other req/s |
| ---------- | --------- | ---------- | ------: | ----------: |
| 2026-12-04 | `364730c` | `v0.1.1` | 2558.55 | Go 1795.99 |
| 2026-12-04 | `364730c` | `v0.1.1` | 2579.13 | Go 1817.38 |
| 2026-12-04 | `1b62b55` | `v0.1.1` | 2540.54 | Go 1779.13 |
| 2026-12-03 | `27bb5b2` | `0.1.5` | 5148.78 | Rust 3932.84 |
| 2026-12-03 | `65bfc9a` | `0.1.5` | 5218.42 | Rust 3918.02 |
<!-- /HISTORY -->

Full history: [`results/history.jsonl`](results/history.jsonl).

## Run locally

Requires V (for `bench/*.vsh` and the V servers) and Go ≥ 1.27 (for `go-server/` + `go-server-bare/`). No Python, no shell scripts — everything is V:

```sh
git clone https://github.com/laravelv/laravel.git  # into ./laravel
v run bench/run.vsh          # builds all four, measures, writes results/latest.json
v run bench/report.vsh results/latest.json   # fold into history + README
```

Tune with `N`, `C`, `WARMUP`, `V_PORT`, `V_BARE_PORT`, `GO_PORT`, `GO_BARE_PORT` env vars.

## CI

[`bench.yml`](.github/workflows/bench.yml) runs on every push here, nightly, manually, and whenever `laravelv/laravel` pushes — via `repository_dispatch` — then commits the numbers back here and posts a summary.

[`integration.yml`](.github/workflows/integration.yml) is the org-wide interop gate: on every push here, nightly, manually, and whenever `laravelv/laravel` or `laravelv/framework` push, it proves everything sits on each other — framework `vet`+`test`, skeleton `fmt`/`vet`/`-check`/tests/bench/docs gates plus a `-prod` build, all seven `laravelv.*` packages `vet`+`test`, a consumer importing `laravel` + every `laravelv.*` package together, and the docs site build — then posts the gate table as the job summary.

To wire the Laravel V repos, keep a notify workflow in each (needs a `BENCH_DISPATCH_TOKEN` secret: a PAT with repo access to this repo). `laravelv/laravel` sends `event_type=laravel`, `laravelv/framework` sends `event_type=framework`, both with `client_payload[sha]`:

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
