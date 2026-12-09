// Fold a bench run into the repo: history, latest, README tables.
//
// Usage: v run bench/report.vsh <run.json> [--rewrite] [--table]
//   - default: append the run to results/history.jsonl, copy it to
//     results/latest.json, and regenerate the README tables.
//   - --rewrite: regenerate the README tables from the existing history
//     without appending (safe to re-run).
//   - --table <run.json>: print the markdown results table to stdout and
//     change nothing (used by CI for the job summary).
import x.json2
import os

struct LoadResult {
	url         string
	requests    int
	concurrency int
	warmup      int
	duration_s  f64
	req_per_sec f64
	ok          int
	failed      int
	p50_ms      f64
	p95_ms      f64
	p99_ms      f64
	ram_mb      f64
}

struct BenchDoc {
	timestamp            string
	endpoint             string
	requests             int
	concurrency          int
	laravel_sha          string
	laravel_go_version   string
	laravel_rust_version string
	runner               string
	results              map[string]LoadResult
}

const start_marker = '<!-- RESULTS -->'
const end_marker = '<!-- /RESULTS -->'
const hstart_marker = '<!-- HISTORY -->'
const hend_marker = '<!-- /HISTORY -->'

fn goversion(doc BenchDoc) string {
	ver := if doc.laravel_go_version != '' {
		doc.laravel_go_version
	} else {
		doc.laravel_rust_version
	}
	if ver == '' {
		return '?'
	}
	if ver.starts_with('v') {
		return ver
	}
	return 'v' + ver
}

fn res_of(doc BenchDoc, key string) LoadResult {
	return doc.results[key] or { LoadResult{} }
}

fn num(x f64) string {
	return '${x:.2f}'
}

fn lat(x f64) string {
	if x <= 0.0 {
		return '-'
	}
	return '${x:.2f}'
}

fn row(name string, r LoadResult) string {
	return '| ${name} | ${num(r.req_per_sec)} | ${num(r.duration_s)} s | ${lat(r.p95_ms)} ms | ${num(r.ram_mb)} | ${r.failed} |'
}

fn table(doc BenchDoc) string {
	mut out := []string{}
	out << start_marker
	out << '_Last run: ${doc.timestamp} · `${doc.endpoint}` · ${doc.requests} reqs, concurrency ${doc.concurrency} · laravel-v @ `${doc.laravel_sha}` · go.laravel.com `${goversion(doc)}` · ${doc.runner}_'
	out << ''
	out << '| Framework | Requests/sec | Duration | p95 latency | RAM (MB) | Failed |'
	out << '| --------- | -----------: | -------: | ----------: | -------: | -----: |'
	out << row('Laravel V', res_of(doc, 'laravel-v'))
	out << row('Bare V', res_of(doc, 'bare-v'))
	out << row('Laravel Go', res_of(doc, 'laravel-go'))
	out << row('Bare Go', res_of(doc, 'bare-go'))
	out << end_marker
	return out.join('\n')
}

fn split_once(s string, sep string) (string, string, bool) {
	idx := s.index(sep) or { return '', '', false }
	return s[..idx], s[idx + sep.len..], true
}

fn history_table(history []BenchDoc) string {
	mut recent := history.clone()
	if recent.len > 5 {
		recent = recent[recent.len - 5..].clone()
	}
	mut out := []string{}
	out << hstart_marker
	out << '| Date (UTC) | laravel-v | go version | V req/s | Bare V | Laravel Go | Bare Go | Rust req/s |'
	out << '| ---------- | --------- | ---------- | ------: | -----: | ---------: | ------: | --------: |'
	for i := recent.len - 1; i >= 0; i-- {
		doc := recent[i]
		lv := res_of(doc, 'laravel-v')
		bv := res_of(doc, 'bare-v')
		lg := res_of(doc, 'laravel-go')
		bg := res_of(doc, 'bare-go')
		rs := res_of(doc, 'laravel-rust')
		out << '| ${doc.timestamp[..10]} | `${doc.laravel_sha}` | `${goversion(doc)}` | ${cell(lv.req_per_sec)} | ${cell(bv.req_per_sec)} | ${cell(lg.req_per_sec)} | ${cell(bg.req_per_sec)} | ${cell(rs.req_per_sec)} |'
	}
	out << hend_marker
	return out.join('\n')
}

fn cell(x f64) string {
	if x <= 0.0 {
		return '-'
	}
	return num(x)
}

fn render(readme string, latest BenchDoc, history []BenchDoc) string {
	before, rest, ok1 := split_once(readme, start_marker)
	_, after, ok2 := split_once(rest, end_marker)
	if !ok1 || !ok2 {
		panic('README results markers not found')
	}
	mut out := before + table(latest) + after
	hbefore, wrest, hok1 := split_once(out, hstart_marker)
	_, wafter, hok2 := split_once(wrest, hend_marker)
	if hok1 && hok2 {
		out = hbefore + history_table(history) + wafter
	}
	return out
}

fn read_history(path string) []BenchDoc {
	mut docs := []BenchDoc{}
	content := os.read_file(path) or { return docs }
	for line in content.split_into_lines() {
		l := line.trim_space()
		if l == '' {
			continue
		}
		docs << json2.decode[BenchDoc](l, json2.DecoderOptions{}) or { continue }
	}
	return docs
}

fn main() {
	mut rewrite := false
	mut table_only := false
	mut run_path := ''
	for a in os.args[1..] {
		if a == '--rewrite' {
			rewrite = true
		} else if a == '--table' {
			table_only = true
		} else {
			run_path = a
		}
	}
	if run_path == '' {
		eprintln('usage: v run bench/report.vsh <run.json> [--rewrite] [--table]')
		exit(1)
	}
	if table_only {
		run_text := os.read_file(run_path) or { panic(err) }
		doc := json2.decode[BenchDoc](run_text, json2.DecoderOptions{}) or { panic(err) }
		println('## Benchmark results')
		println('')
		println(table(doc))
		return
	}
	results_dir := 'results'
	os.mkdir_all(results_dir) or { panic(err) }
	hist_path := results_dir + '/history.jsonl'
	if !rewrite {
		run_text := os.read_file(run_path) or { panic(err) }
		// history.jsonl is line-delimited: store one compact object per
		// line regardless of the input's formatting.
		parsed := json2.decode[map[string]json2.Any](run_text, json2.DecoderOptions{}) or {
			panic(err)
		}
		compact := json2.encode[map[string]json2.Any](parsed, json2.EncoderOptions{})
		mut f := os.open_append(hist_path) or { panic(err) }
		f.writeln(compact) or { panic(err) }
		f.close()
		os.write_file(results_dir + '/latest.json', run_text.trim_space() + '\n') or {
			panic(err)
		}
	}
	history := read_history(hist_path)
	if history.len == 0 {
		panic('no history rows')
	}
	rendered := render(os.read_file('README.md') or { panic(err) }, history.last(), history)
	os.write_file('README.md', rendered) or { panic(err) }
	println('README + results updated')
}
