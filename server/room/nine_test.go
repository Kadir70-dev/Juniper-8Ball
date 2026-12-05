package room_test

import (
	"encoding/json"
	"net/http"
	"sync"
	"testing"
	"time"

	"juniper/server/proto"
)

// Authoritative online 9-ball: both clients ask for game 9, the server racks nine balls, rules with game.ResolveNine,
// respots the 9 after a foul, and both clients replay every shot to the server's digest.
func TestNineBallFullMatchOverBothTransports(t *testing.T) {
	each(t, func(t *testing.T, tr string) {
		s := start(t)
		a, b := dial(t, s, tr, "alice"), dial(t, s, tr, "bob")
		t.Cleanup(func() { a.Close(); b.Close() })
		a.Game, b.Game = 9, 9
		if err := a.Join("nine"); err != nil {
			t.Fatal("alice join:", err)
		}
		if err := b.Join("nine"); err != nil {
			t.Fatal("bob join:", err)
		}
		if err := a.WaitStart(); err != nil {
			t.Fatal(err)
		}
		if err := b.WaitStart(); err != nil {
			t.Fatal(err)
		}
		if a.State.Game != 9 || b.State.Game != 9 {
			t.Fatalf("start state game = %d/%d, want 9", a.State.Game, b.State.Game)
		}
		for i := 10; i < 16; i++ {
			if a.Table.Pocket(i) < 0 {
				t.Fatalf("ball %d on the table in a 9-ball rack", i)
			}
		}
		var wg sync.WaitGroup
		var ea, eb error
		wg.Add(2)
		go func() { defer wg.Done(); _, ea = a.Play(nil, 400) }()
		go func() { defer wg.Done(); _, eb = b.Play(nil, 400) }()
		wg.Wait()
		if ea != nil || eb != nil {
			t.Fatalf("play: alice %v, bob %v", ea, eb)
		}
		if a.Final == nil || b.Final == nil || a.Final.Winner != b.Final.Winner || a.Final.Digest != b.Final.Digest {
			t.Fatalf("clients disagree: %+v %+v", a.Final, b.Final)
		}
		if a.Table.Pocket(9) < 0 {
			t.Fatal("rack ended with the 9 still on the table")
		}
		t.Logf("9-ball rack over %s: %d shots, winner seat %d, digest %s", tr, a.Played, a.Final.Winner, a.Final.Digest)

		// A rematch stays 9-ball and alternates the break.
		if err := a.Send(proto.Msg{T: "rematch"}); err != nil {
			t.Fatal(err)
		}
		if err := b.Send(proto.Msg{T: "rematch"}); err != nil {
			t.Fatal(err)
		}
		if err := a.WaitStart(); err != nil {
			t.Fatal("rematch start:", err)
		}
		if a.State.Game != 9 || a.State.Turn != 1 || a.Table.Pocket(12) < 0 {
			t.Fatalf("rematch: game %d turn %d, want 9-ball with seat 1 breaking", a.State.Game, a.State.Turn)
		}
	})
}

func TestJoinWithTheOtherGameIsRefused(t *testing.T) {
	each(t, func(t *testing.T, tr string) {
		s := start(t)
		a, b := dial(t, s, tr, "alice"), dial(t, s, tr, "bob")
		t.Cleanup(func() { a.Close(); b.Close() })
		a.Game = 9
		if err := a.Join("mix"); err != nil {
			t.Fatal(err)
		}
		if got := code(t, b.Join("mix")); got != "game_mismatch" {
			t.Fatalf("8-ball join into a 9-ball room: %q, want game_mismatch", got)
		}
	})
}

func TestQuickMatchKeepsTheGamesApart(t *testing.T) {
	s := start(t)
	ask := func(q string) string {
		resp, err := http.Get("http://" + s.WSAddr() + "/queue?wait=2" + q)
		if err != nil {
			t.Error(err)
			return "?"
		}
		defer resp.Body.Close()
		var d map[string]string
		json.NewDecoder(resp.Body).Decode(&d)
		return d["room"]
	}
	var nineA, nineB, eight string
	var wg sync.WaitGroup
	wg.Add(3)
	go func() { defer wg.Done(); nineA = ask("&game=9") }()
	go func() { defer wg.Done(); time.Sleep(200 * time.Millisecond); eight = ask("") }()
	go func() { defer wg.Done(); time.Sleep(400 * time.Millisecond); nineB = ask("&game=9") }()
	wg.Wait()
	if nineA == "" || nineA != nineB {
		t.Fatalf("two 9-ball players got %q and %q", nineA, nineB)
	}
	if eight != "" {
		t.Fatalf("a lone 8-ball player was paired: %q", eight)
	}
}
