module main

import veb
import os

// Bare-V bench server: plain `veb`, no framework. Serves GET / with the
// same `{"home":"Home"}` payload as the Go bench servers so the benchmark
// measures framework overhead, not JSON shapes.
//
// Built and served by `bench/run.vsh` (`v -prod -o <out> .`). PORT env
// selects the port (default 8090).
struct App {
	veb.StaticHandler
}

struct Ctx {
	veb.Context
}

@['/'; get]
pub fn (mut app App) index(mut ctx Ctx) veb.Result {
	return ctx.json({
		'home': 'Home'
	})
}

// JSON-list workload: a fixed empty array, byte-identical across all four
// bench servers. It exercises each framework's real dispatch + JSON path
// (the Laravel V app answers from its real `/tasks` handler/ORM).
@['/tasks'; get]
pub fn (mut app App) tasks(mut ctx Ctx) veb.Result {
	return ctx.json([]string{})
}

fn main() {
	port := (os.getenv_opt('PORT') or { '8090' }).int()
	mut app := App{}
	veb.run_at[App, Ctx](mut app, port: port) or { panic(err) }
}
