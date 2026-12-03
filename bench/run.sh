#!/usr/bin/env bash
# End-to-end benchmark driver.
#
# Builds the V app and the Rust bench server, serves both on localhost,
# measures GET / with bench/load.py, and writes one JSON document.
#
# Env:
#   BENCH_ROOT  repo root (default: parent of this script's dir)
#   LARAVEL_DIR checkout of laravel-v/laravel (default: $BENCH_ROOT/laravel)
#   LARAVEL_SHA sha label recorded in results (default: git rev-parse of LARAVEL_DIR)
#   V_PORT      (default 8080)  RUST_PORT (default 8000)
#   N           requests (default 20000)  C (default 200)  WARMUP (default 1000)
#   RESULTS_JSON output path (default: $BENCH_ROOT/results/latest.json)
#   OUT_DIR     build output dir (default: $BENCH_ROOT/.bench-out)
set -euo pipefail

BENCH_ROOT="${BENCH_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
LARAVEL_DIR="${LARAVEL_DIR:-$BENCH_ROOT/laravel}"
V_PORT="${V_PORT:-8080}"
RUST_PORT="${RUST_PORT:-8000}"
N="${N:-20000}"
C="${C:-200}"
WARMUP="${WARMUP:-1000}"
OUT_DIR="${OUT_DIR:-$BENCH_ROOT/.bench-out}"
RESULTS_JSON="${RESULTS_JSON:-$BENCH_ROOT/results/latest.json}"

mkdir -p "$OUT_DIR" "$(dirname "$RESULTS_JSON")"

echo "==> building Laravel V (-prod)"
(cd "$LARAVEL_DIR" && v -prod -o "$OUT_DIR/vapp" .)

echo "==> building Rust bench (release)"
(cd "$BENCH_ROOT" && cargo build --release --offline 2>/dev/null || (cd "$BENCH_ROOT" && cargo build --release))
RUST_BIN="$BENCH_ROOT/target/release/laravel-rust-bench"

LARAVEL_SHA="${LARAVEL_SHA:-$(git -C "$LARAVEL_DIR" rev-parse --short HEAD 2>/dev/null || echo unknown)}"
RUST_VER="$(grep -A2 'name = "laravel-rust"' "$BENCH_ROOT/Cargo.lock" | grep version | head -1 | cut -d'"' -f2)"

RSS_FILE="$OUT_DIR/rss.txt"
: > "$RSS_FILE"
sample_rss() {
  # $1 = pid, $2 = tag — record peak RSS (KB) while the server runs
  local peak=0
  while kill -0 "$1" 2>/dev/null; do
    rss=$(ps -o rss= -p "$1" 2>/dev/null | tr -d ' ' || echo 0)
    rss=${rss:-0}
    if [ "$rss" -gt "$peak" ]; then peak=$rss; fi
    sleep 0.2
  done
  echo "$2 $peak" >> "$RSS_FILE"
}

wait_ready() {
  # $1 = url — poll until 2xx/3xx/4xx (server is up) or timeout
  for _ in $(seq 1 150); do
    code=$(curl -s -o /dev/null -w "%{http_code}" --max-time 2 "$1" || true)
    case "$code" in
      2*|3*|4*) return 0 ;;
    esac
    sleep 1
  done
  echo "server never became ready: $1" >&2
  return 1
}

echo "==> starting servers"
"$OUT_DIR/vapp" & V_PID=$!
"$RUST_BIN" & RUST_PID=$!
trap 'kill $V_PID $RUST_PID 2>/dev/null || true' EXIT

sample_rss "$V_PID" vapp &
sample_rss "$RUST_PID" rust &

wait_ready "http://localhost:$V_PORT/"
wait_ready "http://localhost:$RUST_PORT/"

echo "==> measuring Laravel V (:$V_PORT)"
V_JSON=$(python3 "$BENCH_ROOT/bench/load.py" "http://localhost:$V_PORT/" "$N" "$C" "$WARMUP")
echo "    $V_JSON"
echo "==> measuring Laravel Rust (:$RUST_PORT)"
R_JSON=$(python3 "$BENCH_ROOT/bench/load.py" "http://localhost:$RUST_PORT/" "$N" "$C" "$WARMUP")
echo "    $R_JSON"

kill $V_PID $RUST_PID 2>/dev/null || true
sleep 1
trap - EXIT

V_RSS=$(awk '$1=="vapp"{v=$2} END{print v+0}' "$RSS_FILE")
R_RSS=$(awk '$1=="rust"{v=$2} END{print v+0}' "$RSS_FILE")

python3 - "$V_JSON" "$R_JSON" <<EOF > "$RESULTS_JSON"
import json, sys, datetime
v = json.loads(sys.argv[1]); r = json.loads(sys.argv[2])
doc = {
  "timestamp": datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds"),
  "endpoint": "GET /",
  "requests": $N,
  "concurrency": $C,
  "laravel_sha": "$LARAVEL_SHA",
  "laravel_rust_version": "$RUST_VER",
  "runner": "$(uname -srm)",
  "results": {
    "laravel-v": {**v, "ram_mb": round($V_RSS / 1024, 2)},
    "laravel-rust": {**r, "ram_mb": round($R_RSS / 1024, 2)},
  },
}
print(json.dumps(doc, indent=2))
EOF

echo "==> wrote $RESULTS_JSON"
cat "$RESULTS_JSON"
