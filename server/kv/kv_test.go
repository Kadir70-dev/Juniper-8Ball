package kv

import (
	"fmt"
	"os"
	"sync"
	"sync/atomic"
	"testing"
	"time"
)

// Each test runs on Memory and, when JUNIPER_TEST_REDIS is set (host:port), on a real Redis.
func stores(t *testing.T) map[string]Store {
	out := map[string]Store{"memory": NewMemory()}
	if addr := os.Getenv("JUNIPER_TEST_REDIS"); addr != "" {
		r, err := NewRedis(addr)
		if err != nil {
			t.Fatal(err)
		}
		r.Do("FLUSHDB")
		out["redis"] = r
	}
	return out
}

func TestSetGetExpiryPresenceRevocation(t *testing.T) {
	for name, s := range stores(t) {
		t.Run(name, func(t *testing.T) {
			s.Set("k", "v", 150*time.Millisecond)
			if v, ok, err := s.Get("k"); err != nil || !ok || v != "v" {
				t.Fatalf("get %q %v %v", v, ok, err)
			}
			time.Sleep(250 * time.Millisecond)
			if _, ok, _ := s.Get("k"); ok {
				t.Fatal("value outlived its ttl")
			}
			Seen(s, "p1")
			if !Online(s, "p1") || Online(s, "p2") {
				t.Fatal("presence wrong")
			}
			Revoke(s, "tok", time.Minute)
			if !Revoked(s, "tok") || Revoked(s, "other") {
				t.Fatal("revocation wrong")
			}
			s.Del("presence:p1")
			if Online(s, "p1") {
				t.Fatal("delete did not take")
			}
		})
	}
}

// 40 players ask at once: every one is paired with exactly one other, codes are unique per pair, nobody is left out.
func TestPairUnderConcurrency(t *testing.T) {
	for name, s := range stores(t) {
		t.Run(name, func(t *testing.T) {
			var n int64
			codes := make([]string, 40)
			var wg sync.WaitGroup
			for i := range codes {
				wg.Add(1)
				go func(i int) {
					defer wg.Done()
					c, err := s.Pair("8", 3*time.Second, func() string { return fmt.Sprintf("R%d", atomic.AddInt64(&n, 1)) })
					if err != nil {
						t.Error(err)
					}
					codes[i] = c
				}(i)
			}
			wg.Wait()
			count := map[string]int{}
			for _, c := range codes {
				count[c]++
			}
			for c, k := range count {
				if c == "" || k != 2 {
					t.Fatalf("code %q used by %d players: %v", c, k, count)
				}
			}
			if lone, _ := s.Pair("8", 200*time.Millisecond, func() string { return "X" }); lone != "" {
				t.Fatalf("a lone player was paired: %q", lone)
			}
		})
	}
}
