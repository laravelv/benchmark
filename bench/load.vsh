// Concurrent HTTP load generator.
//
// Usage: v run bench/load.vsh <url> <requests> <concurrency> [warmup]
// Runs <warmup> throwaway requests, then <requests> timed requests across a
// <concurrency>-worker pool, and prints one JSON line with the result.
import net.http
import sync
import time
import os

fn hit(url string, res chan bool) {
	r := http.get(url) or {
		res <- false
		return
	}
	res <- (r.status_code == 200)
}

fn phase(url string, total int, workers int) []bool {
	res := chan bool{cap: total}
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
	mut out := []bool{cap: total}
	for _ in 0 .. total {
		out << <-res
	}
	return out
}

fn count_ok(results []bool) int {
	mut ok := 0
	for r in results {
		if r {
			ok++
		}
	}
	return ok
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
	ok := count_ok(results)
	println('{"url": "${url}", "requests": ${n}, "concurrency": ${c}, "warmup": ${warmup}, "duration_s": ${dur_s:.3f}, "req_per_sec": ${f64(n) / dur_s:.2f}, "ok": ${ok}, "failed": ${n - ok}}')
}
