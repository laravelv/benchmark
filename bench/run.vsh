// End-to-end benchmark driver (replaces bench/run.sh).
//
// Builds the V app, the bare-V server and both Go servers, serves all four
// on localhost, measures GET / with bench/load.vsh at the same load, and
// writes one JSON document. Run from the repo root:
//
//	v run bench/run.vsh
//
// Env (all optional):
//   BENCH_ROOT  repo root (default: . — run from the repo root)
//   LARAVEL_DIR checkout of laravelv/skeleton (default: $BENCH_ROOT/laravel)
//   V_PORT      (default 8080)  V_BARE_PORT (default 8090)
//   GO_PORT     (default 8000)  GO_BARE_PORT (default 8010)
//   N           requests (default 20000)  C (default 200)  WARMUP (default 1000)
//   OUT_DIR     build output dir (default: $BENCH_ROOT/.bench-out)
//   RESULTS_JSON output path (default: $BENCH_ROOT/results/latest.json)
//   APP_KEY     encryption key for the Laravel Go server (default: throwaway
//               bench-only key below; override to compare against any env)
import os
import time
import net.http
import x.json2

// Throwaway bench-only key (same format as `go run . key:generate` emits).
// It only encrypts localhost bench cookies; override via APP_KEY.
const bench_app_key = 'base64:bGFyYXZlbHYtYmVuY2gtdGhyb3dhd2F5LWtleS0wMDA='

fn env_or(key string, def string) string {
	v := os.getenv_opt(key) or { return def }
	return if v == '' { def } else { v }
}

fn must_execute(cmd []string) string {
	println('==> ${cmd.join(' ')}')
	r := os.exec(cmd)
	if r.exit_code != 0 {
		panic('command failed (${r.exit_code}): ${cmd.join(' ')}\n${r.output}')
	}
	return r.output
}

fn astr(m map[string]json2.Any, k string) string {
	v := m[k] or { return '?' }
	return match v {
		string { v }
		else { '?' }
	}
}

fn anum(m map[string]json2.Any, k string) f64 {
	v := m[k] or { return -1 }
	return match v {
		int { f64(v) }
		f64 { v }
		else { -1 }
	}
}

fn wait_ready(url string) {
	for _ in 0 .. 150 {
		resp := http.get(url) or {
			time.sleep(time.second)
			continue
		}
		if resp.status_code >= 200 && resp.status_code < 500 {
			return
		}
		time.sleep(time.second)
	}
	panic('server never became ready: ${url}')
}

fn peak_rss_kb(pid int) int {
	$if linux {
		content := os.read_file('/proc/${pid}/status') or { return 0 }
		for line in content.split_into_lines() {
			if line.starts_with('VmHWM:') {
				parts := line.fields()
				if parts.len >= 2 {
					return parts[1].int()
				}
			}
		}
		return 0
	} $else {
		return 0
	}
}

struct Server {
	name string
	bin  string
	env  map[string]string
mut:
	proc &os.Process = unsafe { nil }
}

fn start_server(bin string, env map[string]string) &os.Process {
	mut p := os.new_process(bin)
	p.set_environment(env)
	p.run()
	return p
}

fn timestamp_utc() string {
	// Runners (and bench docs) use UTC; matches old `date -u +%Y-%m-%dT%H:%M:%SZ`.
	return time.now().format_ss().replace(' ', 'T') + '+00:00'
}

fn main() {
	mut bench_root := env_or('BENCH_ROOT', '.')
	orig_dir := os.getwd()
	// Absolute paths everywhere: builds below chdir into each project
	// (V resolves the `.` project dir, it does not accept `./path` args),
	// so every path must survive cwd changes.
	if !os.is_abs_path(bench_root) {
		bench_root = orig_dir + '/' + bench_root
	}
	mut laravel_dir := env_or('LARAVEL_DIR', bench_root + '/laravel')
	if !os.is_abs_path(laravel_dir) {
		laravel_dir = orig_dir + '/' + laravel_dir
	}
	v_port := env_or('V_PORT', '8080')
	v_bare_port := env_or('V_BARE_PORT', '8090')
	go_port := env_or('GO_PORT', '8000')
	go_bare_port := env_or('GO_BARE_PORT', '8010')
	n := env_or('N', '20000')
	c := env_or('C', '200')
	warmup := env_or('WARMUP', '1000')
	mut out_dir := env_or('OUT_DIR', bench_root + '/.bench-out')
	mut results_json := env_or('RESULTS_JSON', bench_root + '/results/latest.json')
	if !os.is_abs_path(out_dir) {
		out_dir = orig_dir + '/' + out_dir
	}
	if !os.is_abs_path(results_json) {
		results_json = orig_dir + '/' + results_json
	}
	app_key := env_or('APP_KEY', bench_app_key)
	// go build appends .exe on Windows; name every output explicitly so
	// spawning works on all platforms.
	mut vapp_bin := out_dir + '/vapp'
	mut vserver_bin := out_dir + '/vserver'
	mut goserver_bin := out_dir + '/goserver'
	mut gobare_bin := out_dir + '/gobareserver'
	$if windows {
		vapp_bin += '.exe'
		vserver_bin += '.exe'
		goserver_bin += '.exe'
		gobare_bin += '.exe'
	}

	os.mkdir_all(out_dir) or { panic(err) }
	os.mkdir_all(bench_root + '/results') or { panic(err) }

	println('==> building Laravel V (-prod)')
	os.chdir(laravel_dir) or { panic(err) }
	must_execute(['v', '-prod', '-o', vapp_bin, '.'])
	os.chdir(orig_dir) or { panic(err) }

	println('==> building bare V (-prod)')
	os.chdir(bench_root + '/v-server') or { panic(err) }
	must_execute(['v', '-prod', '-o', vserver_bin, '.'])
	os.chdir(orig_dir) or { panic(err) }

	println('==> building Laravel Go + bare Go bench servers')
	os.setenv('CGO_ENABLED', '0', true)
	os.chdir(bench_root + '/go-server') or { panic(err) }
	must_execute(['go', 'mod', 'tidy'])
	must_execute(['go', 'build', '-o', goserver_bin, '.'])
	mut go_ver := 'unknown'
	go_list := os.exec(['go', 'list', '-m', 'go.laravel.com'])
	if go_list.exit_code == 0 {
		parts := go_list.output.trim_space().split(' ')
		if parts.len == 2 {
			go_ver = parts[1]
		}
	}
	os.chdir(bench_root + '/go-server-bare') or { panic(err) }
	must_execute(['go', 'mod', 'tidy'])
	must_execute(['go', 'build', '-o', gobare_bin, '.'])
	os.chdir(orig_dir) or { panic(err) }

	sha_out := os.exec(['git', '-C', laravel_dir, 'rev-parse', '--short', 'HEAD'])
	mut laravel_sha := sha_out.output.trim_space()
	if laravel_sha == '' {
		laravel_sha = 'unknown'
	}

	println('==> load generator runs interpreted (v run bench/load.vsh)')

	println('==> starting servers')
	mut servers := []Server{}
	servers << Server{
		name: 'laravel-v'
		bin:  vapp_bin
		env:  {
			'PORT': v_port
		}
	}
	servers << Server{
		name: 'bare-v'
		bin:  vserver_bin
		env:  {
			'PORT': v_bare_port
		}
	}
	servers << Server{
		name: 'laravel-go'
		bin:  goserver_bin
		env:  {
			'PORT':        go_port
			'SERVER_PORT': go_port
			'APP_KEY':     app_key
		}
	}
	servers << Server{
		name: 'bare-go'
		bin:  gobare_bin
		env:  {
			'PORT': go_bare_port
		}
	}
	for mut s in servers {
		s.proc = start_server(s.bin, s.env)
	}
	urls := {
		'laravel-v':  'http://localhost:${v_port}'
		'bare-v':     'http://localhost:${v_bare_port}'
		'laravel-go': 'http://localhost:${go_port}'
		'bare-go':    'http://localhost:${go_bare_port}'
	}
	endpoints := env_or('ENDPOINTS', '/ /tasks').fields()
	for _, endpoint in endpoints {
		for _, url in urls {
			wait_ready(url + endpoint)
		}
	}

	println('==> measuring (N=${n} C=${c} warmup=${warmup} endpoints=${endpoints.join(',')})')
	u := os.uname()
	runner := '${u.sysname} ${u.release} ${u.machine}'
	for ei, endpoint in endpoints {
		mut raws := map[string]string{}
		for _, s in servers {
			port := s.env['PORT'] or { '?' }
			url := (urls[s.name] or { panic('no url for ${s.name}') }) + endpoint
			println('==> measuring ${s.name} (:${port}${endpoint})')
			out := must_execute(['v', 'run', '${bench_root}/bench/load.vsh', url, n, c, warmup])
			line := out.trim_space().split_into_lines().last()
			raws[s.name] = line
		}
		mut ram := map[string]int{}
		for _, s in servers {
			ram[s.name] = peak_rss_kb(s.proc.pid)
		}
		doc := '{"timestamp": "${timestamp_utc()}", "endpoint": "GET ${endpoint}", "requests": ${n}, "concurrency": ${c}, "laravel_sha": "${laravel_sha}", "laravel_go_version": "${go_ver}", "runner": "${runner}", "results": {${results_json_obj(raws, ram)}}}'
		target := if ei == 0 { results_json } else { results_json.all_before('.json') + slug_of(endpoint) + '.json' }
		os.write_file(target, doc + '\n') or { panic(err) }
		println('==> wrote ${target}')
		println(doc)
	}

	for mut s in servers {
		s.proc.signal_kill()
	}
}

fn slug_of(endpoint string) string {
	slug := endpoint.trim('/').replace('/', '-')
	if slug == '' {
		return ''
	}
	return '-' + slug
}

fn results_json_obj(raws map[string]string, ram map[string]int) string {
	mut parts := []string{}
	for _, name in ['laravel-v', 'bare-v', 'laravel-go', 'bare-go'] {
		raw := raws[name] or { '{}' }
		m := json2.decode[map[string]json2.Any](raw, json2.DecoderOptions{}) or {
			map[string]json2.Any{}
		}
		ram_mb := f64(ram[name] or { 0 }) / 1024.0
		parts << '"${name}": {"url": "${astr(m, 'url')}", "requests": ${int(anum(m, 'requests'))}, "concurrency": ${int(anum(m, 'concurrency'))}, "warmup": ${int(anum(m, 'warmup'))}, "duration_s": ${anum(m, 'duration_s'):.3f}, "req_per_sec": ${anum(m, 'req_per_sec'):.2f}, "ok": ${int(anum(m, 'ok'))}, "failed": ${int(anum(m, 'failed'))}, "p50_ms": ${anum(m, 'p50_ms'):.2f}, "p95_ms": ${anum(m, 'p95_ms'):.2f}, "p99_ms": ${anum(m, 'p99_ms'):.2f}, "ram_mb": ${ram_mb:.2f}}'
	}
	return parts.join(',')
}
