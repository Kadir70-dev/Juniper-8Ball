// juniperd is the authoritative online server (first Gate 3 slice: private rooms, JSON lines over TCP).
package main

import (
	"flag"
	"fmt"
	"log"
	"os"

	"juniper/server/engine"
	"juniper/server/room"
)

func main() {
	addr := flag.String("addr", "127.0.0.1:7777", "listen address")
	flag.Parse()
	srv, err := room.Listen(*addr, log.New(os.Stderr, "juniperd ", log.LstdFlags))
	if err != nil {
		fmt.Fprintln(os.Stderr, "refusing to start:", err)
		os.Exit(1)
	}
	fmt.Printf("juniperd listening on %s (sim version %d, replay digest %s)\n", srv.Addr(), engine.Version(), engine.ReplayDigest())
	srv.Serve()
}
