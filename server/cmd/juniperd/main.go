// juniperd is the authoritative online server: private rooms; protobuf over binary WebSocket for game clients and JSON
// lines over TCP for the headless regression client.
package main

import (
	"flag"
	"fmt"
	"log"
	"os"
	"time"

	"juniper/server/engine"
	"juniper/server/proto"
	"juniper/server/room"
)

func main() {
	addr := flag.String("addr", "127.0.0.1:7777", "TCP address for JSON lines clients (empty to disable)")
	ws := flag.String("ws", "127.0.0.1:7778", "WebSocket address for game clients: ws://ADDR/ws (empty to disable)")
	ping := flag.Duration("ping", 10*time.Second, "WebSocket ping interval")
	idle := flag.Duration("idle", 30*time.Second, "drop a WebSocket client that has been silent this long (its seat stays reserved)")
	tracePath := flag.String("trace", "", "write one JSON line per server event to this file")
	flag.Parse()
	srv, err := room.Listen(*addr, log.New(os.Stderr, "juniperd ", log.LstdFlags))
	if err != nil {
		fmt.Fprintln(os.Stderr, "refusing to start:", err)
		os.Exit(1)
	}
	srv.PingEvery, srv.IdleTimeout = *ping, *idle
	if *tracePath != "" {
		f, err := os.Create(*tracePath)
		if err != nil {
			fmt.Fprintln(os.Stderr, err)
			os.Exit(1)
		}
		defer f.Close()
		srv.SetTrace(f)
	}
	if *ws != "" {
		if err := srv.ListenWS(*ws); err != nil {
			fmt.Fprintln(os.Stderr, "websocket:", err)
			os.Exit(1)
		}
	}
	fmt.Printf("juniperd (sim version %d, replay digest %s) tcp=%q ws=ws://%s/ws protocol v%d\n", engine.Version(), engine.ReplayDigest(), srv.Addr(), srv.WSAddr(), proto.Version)
	srv.Serve()
	select {} // WebSocket only: keep serving
}
