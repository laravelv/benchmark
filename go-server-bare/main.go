package main

import (
	"fmt"
	"net/http"
	"os"
)

// Bare-Go bench server: stdlib net/http only, no framework. Serves GET /
// with the same {"home":"Home"} payload as the Laravel Go bench server so
// the benchmark measures framework overhead, not JSON shapes.
//
// Built and served by bench/run.vsh (CGO_ENABLED=0 go build). PORT env
// selects the port (default 8010).
func main() {
	port := os.Getenv("PORT")
	if port == "" {
		port = "8010"
	}
	http.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		fmt.Fprint(w, `{"home":"Home"}`)
	})
	http.HandleFunc("/tasks", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		fmt.Fprint(w, `[]`)
	})
	if err := http.ListenAndServe(":"+port, nil); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
