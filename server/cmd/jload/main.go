// jload plays many simultaneous racks against a running juniperd over WebSocket (two AI clients per room) and reports
// throughput, shot round-trip latency and every error. Usage: jload -ws ws://127.0.0.1:7778/ws -rooms 50 [-game 9]
package main

import (
	"flag"
	"fmt"
	"os"
	"sort"
	"sync"
	"time"

	"juniper/server/client"
)

func main() {
	ws := flag.String("ws", "ws://127.0.0.1:7778/ws", "server WebSocket URL")
	rooms := flag.Int("rooms", 50, "simultaneous rooms (two clients each)")
	gameType := flag.Int("game", 8, "8 or 9")
	flag.Parse()
	var mu sync.Mutex
	var rtts []time.Duration
	var errs []string
	shots, finished := 0, 0
	start := time.Now()
	var wg sync.WaitGroup
	for i := 0; i < *rooms; i++ {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			code := fmt.Sprintf("L%04d%d", i, time.Now().UnixNano()%1000)
			var pair [2]*client.Client
			for s := range pair {
				c, err := client.DialWS(*ws, fmt.Sprintf("p%d_%d", i, s))
				if err != nil {
					mu.Lock()
					errs = append(errs, err.Error())
					mu.Unlock()
					return
				}
				defer c.Close()
				c.Game = *gameType
				if err := c.Join(code); err != nil {
					mu.Lock()
					errs = append(errs, err.Error())
					mu.Unlock()
					return
				}
				pair[s] = c
			}
			for _, c := range pair {
				if err := c.WaitStart(); err != nil {
					mu.Lock()
					errs = append(errs, err.Error())
					mu.Unlock()
					return
				}
			}
			var inner sync.WaitGroup
			for _, c := range pair {
				inner.Add(1)
				go func(c *client.Client) {
					defer inner.Done()
					for n := 0; n < 400 && c.Final == nil; n++ {
						if c.State.Turn != c.Seat || c.State.Winner >= 0 {
							if _, err := c.WaitResult(); err != nil {
								mu.Lock()
								errs = append(errs, err.Error())
								mu.Unlock()
								return
							}
							continue
						}
						t0 := time.Now()
						if _, err := c.Shoot(c.ChooseShot(n)); err != nil {
							mu.Lock()
							errs = append(errs, err.Error())
							mu.Unlock()
							return
						}
						mu.Lock()
						rtts = append(rtts, time.Since(t0))
						shots++
						mu.Unlock()
					}
				}(c)
			}
			inner.Wait()
			if pair[0].Final != nil && pair[1].Final != nil && pair[0].Final.Digest == pair[1].Final.Digest {
				mu.Lock()
				finished++
				mu.Unlock()
			}
		}(i)
	}
	wg.Wait()
	el := time.Since(start)
	sort.Slice(rtts, func(a, b int) bool { return rtts[a] < rtts[b] })
	pct := func(p float64) time.Duration {
		if len(rtts) == 0 {
			return 0
		}
		return rtts[int(p*float64(len(rtts)-1))]
	}
	fmt.Printf("rooms=%d clients=%d game=%d finished_and_agreeing=%d shots=%d elapsed=%s shots_per_s=%.1f rtt_p50=%s rtt_p95=%s rtt_max=%s errors=%d\n",
		*rooms, 2**rooms, *gameType, finished, shots, el.Round(time.Millisecond), float64(shots)/el.Seconds(), pct(.5), pct(.95), pct(1), len(errs))
	for i, e := range errs {
		if i < 5 {
			fmt.Println("error:", e)
		}
	}
	if finished != *rooms || len(errs) > 0 {
		os.Exit(1)
	}
}
