// juniperd is the authoritative online server: private rooms; protobuf over binary WebSocket for game clients and JSON
// lines over TCP for the headless regression client.
package main

import (
	"context"
	"juniper/server/kv"

	"flag"
	"fmt"
	"juniper/server/account"
	"juniper/server/api"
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
	tlsCert := flag.String("tls-cert", "", "TLS certificate file (with -tls-key serves wss:// and https://)")
	tlsKey := flag.String("tls-key", "", "TLS private key file")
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
	srv.TLSCert, srv.TLSKey = *tlsCert, *tlsKey
	// Accounts: JUNIPER_DB_URL (PostgreSQL) and JUNIPER_SIGNING_KEY (at least 32 characters) switch on authenticated play,
	// the ledger, ratings and the leaderboard. Without them the server runs anonymously, as before.
	// JUNIPER_REDIS_ADDR (host:port) shares presence, revoked sessions and the quick-match queue between processes.
	var shared kv.Store
	if addr := os.Getenv("JUNIPER_REDIS_ADDR"); addr != "" {
		r, err := kv.NewRedis(addr)
		if err != nil {
			fmt.Fprintln(os.Stderr, "redis:", err)
			os.Exit(1)
		}
		shared = r
		srv.KV = r
		fmt.Println("shared state in Redis", addr)
	}
	if dbURL := os.Getenv("JUNIPER_DB_URL"); dbURL != "" {
		key := os.Getenv("JUNIPER_SIGNING_KEY")
		if len(key) < 32 {
			fmt.Fprintln(os.Stderr, "JUNIPER_SIGNING_KEY must be at least 32 characters")
			os.Exit(1)
		}
		store, err := account.Open(context.Background(), dbURL)
		if err != nil {
			fmt.Fprintln(os.Stderr, "database:", err)
			os.Exit(1)
		}
		defer store.Close()
		a := api.New(store, account.NewSigner([]byte(key)), log.New(os.Stderr, "api ", log.LstdFlags))
		srv.Auth, srv.Results, srv.Routes = a.Authenticate, a, a.Routes()
		if shared != nil {
			a.KV = shared
		}
		fmt.Println("accounts enabled (PostgreSQL)")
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
