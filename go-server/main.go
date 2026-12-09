package main

import (
	laravel "go.laravel.com"
	"go.laravel.com/config"
	"go.laravel.com/routing"
	"go.laravel.com/web"
)

// Minimal Laravel Go bench server: serves GET / through the real
// go.laravel.com router so CI compares framework-to-framework
// (Laravel V on :8080 vs this server on :8000 via PORT=8000).
// No database, no migrations — just the router, like the 2026
// laravel-framework-benchmarking-2026 laravel-go app reduced to one route.
func Web(route *routing.Router, _ *config.Config) {
	route.Get("/", func(_ *web.Request) *web.Response {
		return web.JSON(map[string]string{"home": "Home"})
	})
	route.Get("/tasks", func(_ *web.Request) *web.Response {
		return web.JSON([]string{})
	})
}

func main() {
	laravel.Run(laravel.Options{
		Routes: laravel.Routes{
			Health: "/up",
			Web:    Web,
		},
	})
}
