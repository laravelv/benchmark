#!/usr/bin/env bash
# End-to-end benchmark driver.
#
# Builds the V app and the Laravel Go bench server, serves both on localhost,
# measures GET / with bench/load.py, and writes one JSON document.
#
# Env:
#   BENCH_ROOT  repo root (default: parent of this script's dir)
#   LARAVEL_DIR checkout of laravelv/laravel (default: $BENCH_ROOT/laravel)
#   LARAVEL_SHA sha label recorded in results (default: git rev-parse of LARAVEL_DIR)
#   V_PORT      (default 8080)  GO_PORT (default 8000)
#   N           requests (default 20000)  C (default 200)  WARMUP (default 1000)
#   RESULTS_JSON output path (default: $BENCH_ROOT/results/latest.json)
#   OUT_DIR     build output dir (default: $BENCH_ROOT/.bench-out)
set -euo pipefail

BENCH_ROOT="${BENCH_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
LARAVEL_DIR="${LARAVEL_DIR:-$BENCH_ROOT/laravel}"
V_PORT="${V_PORT:-8080}"
GO_PORT="${GO_PORT:-8000}"
N="${N:-20000}"
C="${C:-200}"
WARMUP="${WARMUP:-1000}"
OUT_DIR="${OUT_DIR:-$BENCH_ROOT/.bench-out}"
RESULTS_JSON="${RESULTS_JSON:-$BENCH_ROOT/results/latest.json}"

mkdir -p "$OUT_DIR" "$(dirname "$RESULTS_JSON")"

# Laravel Go encrypts cookies/sessions and refuses to listen without a key
# (framework `crypt.ErrMissingKey`). The reference scaffold ships an empty
# APP_KEY in `.env.example`; the bench server has no `.env`, so mint an
# ephemeral `base64:<32 random bytes>` key per run (same format as
# `go run . key:generate`). An explicit APP_KEY in the environment wins.
if [ -z "${APP_KEY:-}" ]; then
  APP_KEY="base64:$(python3 -c 'import base64,os;print(base64.b64encode(os.urandom(32)).decode())')"
  export APP_KEY
fi

echo "==> building Laravel V (-prod)"
(cd "$LARAVEL_DIR" && v -prod -o "$OUT_DIR/vapp" .)

echo "==> building Laravel Go bench server"
(cd "$BENCH_ROOT/go-server" && go mod tidy && CGO_ENABLED=0 go build -o "$OUT_DIR/goserver" .)
GO_BIN="$OUT_DIR/goserver"

LARAVEL_SHA="${LARAVEL_SHA:-$(git -C "$LARAVEL_DIR" rev-parse --short HEAD 2>/dev/null || echo unknown)}"
GO_VER="$(cd "$BENCH_ROOT/go-server" && go list -m go.laravel.com 2>/dev/null | awk '{print $2}' || echo unknown)"

RSS_FILE="$OUT_DIR/rss.txt"
: > "$RSS_FILE"
sample_rss() {
  # $1 = pid, $2 = tag — record peak RSS (KB) while the server runs
  local peak=0
  while kill -0 "$1" 2>/dev/null; do
    rss=$(ps -o rss= -p "$1" 2>/dev/null | tr -cd '0-9' || true)
    rss=${rss:-0}
    if [ "$rss" -gt "$peak" ]; then peak=rss; fi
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
PORT="$GO_PORT" "$GO_BIN" & GO_PID=$!
trap 'kill $V_PID $GO_PID 2>/dev/null || true' EXIT

sample_rss "$V_PID" vapp &
sample_rss "$GO_PID" goserver &

wait_ready "http://localhost:$V_PORT/"
wait_ready "http://localhost:$GO_PORT/"

echo "==> measuring Laravel V (:$V_PORT)"
V_JSON=$(python3 "$BENCH_ROOT/bench/load.py" "http://localhost:$V_PORT/" "$N" "$C" "$WARMUP")
echo "    $V_JSON"
echo "==> measuring Laravel Go (:$GO_PORT)"
G_JSON=$(python3 "$BENCH_ROOT/bench/load.py" "http://localhost:$GO_PORT/" "$N" "$C" "$WARMUP")
echo "    $G_JSON"

kill $V_PID $GO_PID 2>/dev/null || true
sleep 1
trap - EXIT

echo '==> RSS samples (tag peak_kb):'
cat "$RSS_FILE" || true

V_RSS=$(awk '$1=="vapp"{v=$2} END{print v+0}' "$RSS_FILE")
G_RSS=$(awk '$1=="goserver"{v=$2} END{print v+0}' "$RSS_FILE")

python3 - "$V_JSON" "$G_JSON" <<EOF > "$RESULTS_JSON"
import json, sys, datetime
v = json.loads(sys.argv[1]); g = json.loads(sys.argv[2])
doc = {
  "timestamp": datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds"),
  "endpoint": "GET /",
  "requests": $N,
  "concurrency": $C,
  "laravel_sha": "$LARAVEL_SHA",
  "laravel_go_version": "$GO_VER",
  "runner": "$(uname -srm)",
  "results": {
    "laravel-v": {**v, "ram_mb": round($V_RSS / 1024, 2)},
    "laravel-go": {**g, "ram_mb": round($G_RSS / 1024, 2)},
  },
}
print(json.dumps(doc, indent=2))
EOF

echo "==> wrote $RESULTS_JSON"
cat "$RESULTS_JSON"
