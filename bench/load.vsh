// Concurrent HTTP load generator with latency percentiles.
//
// Usage: v run bench/load.vsh <url> <requests> <concurrency> [warmup]
// Runs <warmup> throwaway requests, then <requests> timed requests across a
// <concurrency>-worker pool, and prints one JSON line: throughput, ok/failed
// counts, and p50/p95/p99 latency in milliseconds.
import net.http
import sync
import time
import os

fn hit(url string, res chan f64) {
	start := time.now()
	r := http.get(url) or {
		res <- -1.0
		return
	}
	dur_ms := f64(time.since(start).nanoseconds()) / 1e6
	if r.status_code == 200 {
		res <- dur_ms
		return
	}
	res <- -1.0
}

fn phase(url string, total int, workers int) []f64 {
	res := chan f64{cap: total}
	mut wg := sync.new_waitgroup()
	per := total / workers
	rest := total % workers
	for i in 0 .. workers {
		n := if i == 0 { per + rest } else { per }
		wg.go(fn [url, n, res] () {
			for _ in 0 .. n {
				hit(url, res)
			}
		})
	}
	wg.wait()
	mut out := []f64{cap: total}
	for _ in 0 .. total {
		out << <-res
	}
	return out
}

fn percentile(sorted []f64, p f64) f64 {
	if sorted.len == 0 {
		return 0.0
	}
	mut idx := int(f64(sorted.len - 1) * p / 100.0)
	if idx < 0 {
		idx = 0
	}
	if idx >= sorted.len {
		idx = sorted.len - 1
	}
	return sorted[idx]
}

fn main() {
	if os.args.len < 4 {
		eprintln('usage: v run bench/load.vsh <url> <requests> <concurrency> [warmup]')
		exit(1)
	}
	url := os.args[1]
	n := os.args[2].int()
	c := os.args[3].int()
	mut warmup := 1000
	if os.args.len > 4 {
		warmup = os.args[4].int()
	}

	if warmup > 0 {
		phase(url, warmup, c)
	}
	start := time.now()
	results := phase(url, n, c)
	dur_s := time.since(start).seconds()
	mut ok := 0
	mut lat := []f64{}
	for d in results {
		if d >= 0.0 {
			ok++
			lat << d
		}
	}
	lat.sort()
	p50 := percentile(lat, 50.0)
	p95 := percentile(lat, 95.0)
	p99 := percentile(lat, 99.0)
	println('{"url": "${url}", "requests": ${n}, "concurrency": ${c}, "warmup": ${warmup}, "duration_s": ${dur_s:.3f}, "req_per_sec": ${f64(n) / dur_s:.2f}, "ok": ${ok}, "failed": ${n - ok}, "p50_ms": ${p50:.2f}, "p95_ms": ${p95:.2f}, "p99_ms": ${p99:.2f}}')
}
